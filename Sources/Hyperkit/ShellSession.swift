import Foundation
import WebKit

/// Requests made as the person signed in to the app's pages, by something
/// in the app that has no page: an App Intent that Siri or Shortcuts runs, a
/// widget's timeline, a share extension's host.
///
/// The pages keep who is signed in in a cookie, in the store every web view
/// shares (protocol, "Sessions"). A session borrows those cookies, asks the
/// server for a page it already has, in the format that suits (words to say,
/// a PDF to print), and hands back any cookie the server set or changed. So
/// there is nothing new to sign in to, no token to mint, and nothing for
/// the server to add but an answer in another format.
///
///     let session = await ShellSession(configuration: configuration)
///     let answer = try await session.get(url, as: "text/plain")
///     return .result(dialog: IntentDialog(stringLiteral: answer.text))
///
/// The app gives the URLs: links its server documents, under its origin.
/// What a server does for these requests is in the protocol, "Requests
/// without a page".
@MainActor
public final class ShellSession {
    /// What the server sent back.
    public struct Answer {
        public let data: Data
        public let response: HTTPURLResponse

        /// The body as text.
        public var text: String { String(decoding: data, as: UTF8.self) }
    }

    /// The server did not give what was asked for. Thrown from an App
    /// Intent, Siri says it: the server's own words when it sent some as
    /// `text/plain`, and otherwise a sentence for the status.
    public struct Refused: Error, CustomLocalizedStringResourceConvertible {
        /// The response's status. 200 when the answer came but was not the
        /// type asked for: a sign-in page where words were wanted.
        public let status: Int
        /// What the server said, when it answered in plain text.
        public let words: String?

        public init(status: Int, words: String?) {
            self.status = status
            self.words = words
        }

        /// The server wants the person to sign in (401).
        public var signedOut: Bool { status == 401 }

        public var localizedStringResource: LocalizedStringResource {
            if let words { return "\(words)" }
            let app = Bundle.main.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String
                ?? Bundle.main.object(forInfoDictionaryKey: "CFBundleName") as? String ?? "the app"
            return signedOut ? "Open \(app) and sign in first." : "\(app) couldn't do that just now."
        }
    }

    private let session: URLSession
    private let cookies = WKWebsiteDataStore.default().httpCookieStore
    private let userAgent: String
    /// What each cookie was when it was borrowed, to tell what changed.
    private var borrowed: [String: String] = [:]

    /// Borrows the web views' cookies. The configuration is the one the
    /// app's screens have, so the server hears the same product and build.
    public init(configuration: ShellConfiguration = ShellConfiguration()) async {
        let ephemeral = URLSessionConfiguration.ephemeral
        ephemeral.httpCookieAcceptPolicy = .always
        for cookie in await cookies.allCookies() {
            ephemeral.httpCookieStorage?.setCookie(cookie)
            borrowed[Self.key(cookie)] = cookie.value
        }
        userAgent = configuration.userAgentSuffix
        session = URLSession(configuration: ephemeral)
    }

    /// Sends the request as it is, following redirects as a browser does,
    /// and returns whatever came back. `get` and `submit` are this, checked.
    public func send(_ request: URLRequest) async throws -> Answer {
        var request = request
        if request.value(forHTTPHeaderField: "User-Agent") == nil {
            request.setValue(userAgent, forHTTPHeaderField: "User-Agent")
        }
        let (data, response) = try await session.data(for: request)
        await handBack()
        guard let response = response as? HTTPURLResponse else { throw URLError(.badServerResponse) }
        return Answer(data: data, response: response)
    }

    /// Asks for the page as `type` ("text/plain", "application/pdf").
    /// Throws `Refused` unless that is what came.
    public func get(_ url: URL, as type: String) async throws -> Answer {
        var request = URLRequest(url: url)
        request.setValue(type, forHTTPHeaderField: "Accept")
        return try Self.checked(try await send(request), is: type)
    }

    /// Fills in a form on the page at `url` and submits it as a browser
    /// would: to the form's own address, with the fields it hides (the
    /// token a server checks on a form), asking for the result as `type`.
    /// The form is the first one that has a field of every name in `fields`.
    public func submit(formAt url: URL, fields: [String: String], as type: String) async throws -> Answer {
        var page = URLRequest(url: url)
        page.setValue("text/html", forHTTPHeaderField: "Accept")
        let loaded = try Self.checked(try await send(page), is: "text/html")
        guard let form = ShellForm.find(in: loaded.text, at: loaded.response.url ?? url, with: Array(fields.keys)) else {
            throw Refused(status: 200, words: nil)
        }
        var request = URLRequest(url: form.action)
        request.httpMethod = "POST"
        request.setValue(type, forHTTPHeaderField: "Accept")
        request.setValue("application/x-www-form-urlencoded", forHTTPHeaderField: "Content-Type")
        request.httpBody = ShellForm.encode(form.hidden + fields.sorted { $0.key < $1.key }.map { ($0.key, $0.value) })
        return try Self.checked(try await send(request), is: type)
    }

    static func checked(_ answer: Answer, is type: String) throws -> Answer {
        let status = answer.response.statusCode
        let mime = answer.response.mimeType
        if (200..<300).contains(status), mime == type { return answer }
        let words = mime == "text/plain" && !answer.data.isEmpty && answer.data.count <= 500 ? answer.text : nil
        throw Refused(status: status, words: (200..<300).contains(status) ? nil : words)
    }

    /// Gives the web views the cookies the server set or changed, so the
    /// pages and this stay the one session.
    private func handBack() async {
        for cookie in session.configuration.httpCookieStorage?.cookies ?? [] where borrowed[Self.key(cookie)] != cookie.value {
            await cookies.setCookie(cookie)
            borrowed[Self.key(cookie)] = cookie.value
        }
    }

    private static func key(_ cookie: HTTPCookie) -> String {
        "\(cookie.domain)\t\(cookie.path)\t\(cookie.name)"
    }
}

/// A form read out of a page's HTML: where it goes and what it hides.
/// Enough of a parser for the forms servers render, not for all of HTML.
struct ShellForm {
    let action: URL
    let hidden: [(String, String)]

    /// The first form posted with a field of every name in `names`.
    static func find(in html: String, at page: URL, with names: [String]) -> ShellForm? {
        for form in matches("<form\\b([^>]*)>(.*?)</form>", in: html) {
            let attributes = attributes(of: form[0])
            guard attributes["method"]?.lowercased() == "post" else { continue }
            var hidden: [(String, String)] = []
            var named: Set<String> = []
            for field in matches("<(?:input|select|textarea)\\b([^>]*)>", in: form[1]) {
                let field = Self.attributes(of: field[0])
                guard let name = field["name"] else { continue }
                named.insert(name)
                if field["type"]?.lowercased() == "hidden", !names.contains(name) {
                    hidden.append((name, field["value"] ?? ""))
                }
            }
            guard names.allSatisfy(named.contains) else { continue }
            // No address is the page's own, as in a browser.
            let address = attributes["action"] ?? ""
            guard let action = address.isEmpty ? page : URL(string: address, relativeTo: page)?.absoluteURL else { continue }
            return ShellForm(action: action, hidden: hidden)
        }
        return nil
    }

    /// Fields the way a browser posts them.
    static func encode(_ fields: [(String, String)]) -> Data {
        var allowed = CharacterSet.alphanumerics
        allowed.insert(charactersIn: "-._~")
        let encode = { (text: String) in text.addingPercentEncoding(withAllowedCharacters: allowed) ?? "" }
        return Data(fields.map { "\(encode($0.0))=\(encode($0.1))" }.joined(separator: "&").utf8)
    }

    private static func attributes(of tag: String) -> [String: String] {
        var found: [String: String] = [:]
        for pair in matches("([\\w:-]+)\\s*=\\s*(?:\"([^\"]*)\"|'([^']*)')", in: tag) {
            found[pair[0].lowercased()] = unescaped(pair[1].isEmpty ? pair[2] : pair[1])
        }
        return found
    }

    private static func unescaped(_ text: String) -> String {
        [("&quot;", "\""), ("&#39;", "'"), ("&#x27;", "'"), ("&lt;", "<"), ("&gt;", ">"), ("&amp;", "&")]
            .reduce(text) { $0.replacingOccurrences(of: $1.0, with: $1.1) }
    }

    /// Each match's capture groups, empty where a group did not take part.
    private static func matches(_ pattern: String, in text: String) -> [[String]] {
        guard let regex = try? NSRegularExpression(pattern: pattern, options: [.caseInsensitive, .dotMatchesLineSeparators]) else { return [] }
        return regex.matches(in: text, range: NSRange(text.startIndex..., in: text)).map { match in
            (1..<match.numberOfRanges).map { Range(match.range(at: $0), in: text).map { String(text[$0]) } ?? "" }
        }
    }
}
