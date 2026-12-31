import CryptoKit
import Foundation

/// What a notification says, as the page's own server wrote it and sealed
/// it for this device (protocol: "Notifications"). Whoever carries it (the
/// push service, the app's maker) sees that something was sent and not what.
public struct SealedNotice: Codable, Equatable, Sendable {
    public var title: String
    public var body: String
    /// Where it leads, on the server it came from: "/orders/7".
    public var path: String?
    /// Notices with the same one are stacked together. The path, when unsaid.
    public var thread: String?
    /// The server's own word for itself, handed to the app with the tap: for
    /// an app that knows several, or one server at several addresses.
    public var server: String?

    public init(title: String, body: String, path: String? = nil, thread: String? = nil, server: String? = nil) {
        self.title = title
        self.body = body
        self.path = path
        self.thread = thread
        self.server = server
    }

    /// Opened with the one key among `keys` that opens it: AES-256-GCM over
    /// JSON, `box` its nonce, the sealed words and the tag, bound to `id`.
    /// Nil when none does: another device's, altered, or another's id.
    public static func open(_ box: Data, id: String, keys: [Data]) -> SealedNotice? {
        guard let sealed = try? AES.GCM.SealedBox(combined: box) else { return nil }
        for key in keys {
            guard let words = try? AES.GCM.open(sealed, using: SymmetricKey(data: key), authenticating: Data(id.utf8)) else { continue }
            return try? JSONDecoder().decode(SealedNotice.self, from: words)
        }
        return nil
    }
}
