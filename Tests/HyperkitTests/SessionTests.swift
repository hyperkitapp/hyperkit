import XCTest
import WebKit
import Network
@testable import Hyperkit

/// Requests without a page (`ShellSession`): they go out as the person the
/// web views are signed in as, and a form is posted as a browser posts it.
final class SessionTests: XCTestCase {
    /// A server that says back what it was sent. `/words` is plain text
    /// naming the cookie it got, and sets another; `/form` is a page with
    /// two forms; `/made` takes the second one; `/out` wants a sign-in.
    final class Server: @unchecked Sendable {
        let listener: NWListener
        var port: UInt16 { listener.port?.rawValue ?? 0 }

        static let page = """
        <html><body>
          <form action="/search" method="get"><input type="search" name="q"></form>
          <form class="new" action="/made?from=a&amp;b" accept-charset="UTF-8" method="post">
            <input type="hidden" name="authenticity_token" value="tok&quot;en" autocomplete="off">
            <input type='hidden' name='_method' value='put'>
            <input type="text" name="thing[name]">
            <input type="checkbox" name="thing[box]" value="1">
          </form>
        </body></html>
        """

        /// The whole request: a posted body can come after its headers.
        static func read(_ connection: NWConnection, _ soFar: Data, _ done: @escaping @Sendable (String) -> Void) {
            connection.receive(minimumIncompleteLength: 1, maximumLength: 65_536) { data, _, ended, _ in
                let all = soFar + (data ?? Data())
                let text = String(decoding: all, as: UTF8.self)
                let parts = text.components(separatedBy: "\r\n\r\n")
                let length = text.lowercased().components(separatedBy: "content-length: ").dropFirst().first
                    .flatMap { Int($0.prefix { $0.isNumber }) } ?? 0
                if parts.count > 1, parts.dropFirst().joined(separator: "\r\n\r\n").utf8.count >= length || ended {
                    done(text)
                } else if ended || data == nil {
                    done(text)
                } else {
                    read(connection, all, done)
                }
            }
        }

        init() throws {
            listener = try NWListener(using: .tcp, on: .any)
            listener.newConnectionHandler = { connection in
                connection.start(queue: .global())
                Self.read(connection, Data()) { request in
                    let line = request.prefix { $0 != "\r" }
                    let header = { (name: String) in
                        request.components(separatedBy: "\r\n").first { $0.lowercased().hasPrefix(name + ":") }?
                            .dropFirst(name.count + 1).trimmingCharacters(in: .whitespaces) ?? ""
                    }
                    var status = "200 OK", type = "text/plain", extra = "", body = ""
                    if line.hasPrefix("GET /words") {
                        body = "cookie=\(header("cookie")) agent=\(header("user-agent")) accept=\(header("accept"))"
                        extra = "Set-Cookie: fresh=2; Path=/\r\n"
                    } else if line.hasPrefix("GET /form") {
                        type = "text/html"
                        body = Self.page
                    } else if line.hasPrefix("POST /made") {
                        body = "\(line)|\(request.components(separatedBy: "\r\n\r\n").last ?? "")"
                    } else if line.hasPrefix("GET /out") {
                        status = "401 Unauthorized"
                        body = "Sign in to the shed first."
                    } else {
                        status = "500 Internal Server Error"
                        type = "text/html"
                        body = "<h1>No</h1>"
                    }
                    let head = "HTTP/1.1 \(status)\r\nContent-Type: \(type)\r\n\(extra)Content-Length: \(body.utf8.count)\r\nConnection: close\r\n\r\n"
                    connection.send(content: Data((head + body).utf8), isComplete: true, completion: .contentProcessed { _ in connection.cancel() })
                }
            }
            let ready = DispatchSemaphore(value: 0)
            listener.stateUpdateHandler = { if case .ready = $0 { ready.signal() } }
            listener.start(queue: .global())
            _ = ready.wait(timeout: .now() + 5)
        }
    }

    @MainActor
    func testARequestGoesOutAsThePersonThePagesAreSignedInAsAndNewCookiesComeBack() async throws {
        let server = try Server()
        defer { server.listener.cancel() }
        let base = URL(string: "http://127.0.0.1:\(server.port)")!
        let store = WKWebsiteDataStore.default().httpCookieStore
        let signedIn = HTTPCookie(properties: [.name: "session", .value: "abc", .domain: "127.0.0.1", .path: "/"])!
        await store.setCookie(signedIn)

        var configuration = ShellConfiguration()
        configuration.userAgentProduct = "Shed"
        configuration.build = 12
        let session = await ShellSession(configuration: configuration)
        let answer = try await session.get(base.appendingPathComponent("words"), as: "text/plain")

        XCTAssertTrue(answer.text.contains("cookie=session=abc"), answer.text)
        XCTAssertTrue(answer.text.contains("agent=Shed/12"), answer.text)
        XCTAssertTrue(answer.text.contains("accept=text/plain"), answer.text)
        // What the server set is the web views' now too.
        let after = await store.allCookies()
        XCTAssertEqual(after.first { $0.name == "fresh" && $0.domain == "127.0.0.1" }?.value, "2")

        for cookie in after where cookie.domain == "127.0.0.1" { await store.deleteCookie(cookie) }
    }

    @MainActor
    func testAFormIsPostedToItsOwnAddressWithWhatItHides() async throws {
        let server = try Server()
        defer { server.listener.cancel() }
        let base = URL(string: "http://127.0.0.1:\(server.port)")!
        let session = await ShellSession()
        let answer = try await session.submit(
            formAt: base.appendingPathComponent("form"),
            fields: ["thing[name]": "Camping gear & co", "thing[box]": "1"], as: "text/plain")

        let parts = answer.text.components(separatedBy: "|")
        XCTAssertTrue(parts[0].hasPrefix("POST /made?from=a&b "), parts[0])
        XCTAssertEqual(parts[1], "authenticity_token=tok%22en&_method=put&thing%5Bbox%5D=1&thing%5Bname%5D=Camping%20gear%20%26%20co")
    }

    @MainActor
    func testARefusalSaysTheServersWordsOrOneForTheStatus() async throws {
        let server = try Server()
        defer { server.listener.cancel() }
        let base = URL(string: "http://127.0.0.1:\(server.port)")!
        let session = await ShellSession()

        do {
            _ = try await session.get(base.appendingPathComponent("out"), as: "text/plain")
            XCTFail("a 401 is refused")
        } catch let refused as ShellSession.Refused {
            XCTAssertTrue(refused.signedOut)
            XCTAssertEqual(refused.words, "Sign in to the shed first.")
            XCTAssertEqual(String(localized: refused.localizedStringResource), "Sign in to the shed first.")
        }

        do {
            _ = try await session.get(base.appendingPathComponent("broken"), as: "text/plain")
            XCTFail("a 500 is refused")
        } catch let refused as ShellSession.Refused {
            XCTAssertEqual(refused.status, 500)
            XCTAssertNil(refused.words)
            XCTAssertTrue(String(localized: refused.localizedStringResource).hasSuffix("couldn't do that just now."))
        }

        // The right status with the wrong type is no answer: a sign-in page
        // where words were asked for.
        do {
            _ = try await session.get(base.appendingPathComponent("form"), as: "text/plain")
            XCTFail("a page is not words")
        } catch let refused as ShellSession.Refused {
            XCTAssertEqual(refused.status, 200)
            XCTAssertNil(refused.words)
        }
    }

    func testOnlyAPostedFormWithEveryFieldIsTheForm() {
        let page = URL(string: "https://x.test/things/new")!
        XCTAssertNil(ShellForm.find(in: Server.page, at: page, with: ["q"]), "a form that gets is not submitted")
        XCTAssertNil(ShellForm.find(in: Server.page, at: page, with: ["thing[name]", "missing"]))
        let form = ShellForm.find(in: Server.page, at: page, with: ["thing[name]"])
        XCTAssertEqual(form?.action.absoluteString, "https://x.test/made?from=a&b")
        XCTAssertEqual(form?.hidden.map(\.0), ["authenticity_token", "_method"])

        // No action is the page itself, as in a browser. Phoenix hides
        // `_csrf_token`; it is carried like any other.
        let own = #"<form method="POST"><input name="_csrf_token" type="hidden" value="t"><input name="note"></form>"#
        let bare = ShellForm.find(in: own, at: page, with: ["note"])
        XCTAssertEqual(bare?.action, page)
        XCTAssertEqual(bare?.hidden.first?.1, "t")
    }
}
