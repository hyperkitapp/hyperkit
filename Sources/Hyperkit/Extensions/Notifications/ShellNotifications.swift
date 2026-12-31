import Combine
import Foundation
import HyperkitNotices
import WebKit
import os
#if os(iOS)
import UIKit
import UserNotifications
#endif

/// Notifications a page's own server sends to this device (protocol:
/// "Notifications"). The page asks; the app asks the person, registers with
/// the push service, makes a key for that page's origin, and hands the page
/// where to send and what to seal with. The words are opened on the device
/// (`HyperkitNotices`), so no one that carries them reads them.
///
/// The page asks through `window.shellNotifications` and is answered with
/// `shell:notifications` window events.
@MainActor
public final class ShellNotifications: ShellExtension {
    public static let kind = "notifications"
    nonisolated static let log = Logger(subsystem: "Hyperkit", category: "notifications")

    /// An app says it takes them by naming the keychain group it shares
    /// with its notification service extension.
    public nonisolated static func available(in bundle: Bundle) -> Bool {
        #if os(iOS)
        return NoticeKeys.group(in: bundle) != nil
        #else
        return false
        #endif
    }

    /// The system's side, or a stand-in under test.
    static var system: any ShellNotificationSystem = {
        #if os(iOS)
        return AppNotifications.shared
        #else
        return NoNotifications()
        #endif
    }()

    /// A notification the person pressed, until the app has taken it
    /// (`take()`): the press can be what launched the app.
    public struct Pressed: Equatable, Sendable {
        /// Where it leads on its server.
        public var path: String
        /// The server's word for itself, when it gave one.
        public var server: String?

        public init(path: String, server: String? = nil) {
            self.path = path
            self.server = server
        }

        /// The page at `origin`; nil for a path that would leave it.
        public func url(on origin: URL) -> URL? { ShellWalk.page(path, on: origin) }
    }

    public static let pressed = CurrentValueSubject<Pressed?, Never>(nil)

    /// Whether the page at a path is what the person is looking at: the
    /// app's to answer, since it has the stack. A notice about it is then
    /// not shown over it.
    public static var showing: ((String) -> Bool)?

    /// The app opened what was pressed.
    public static func take() { pressed.send(nil) }

    private weak var page: WKWebView?

    public init(page: WKWebView) { self.page = page }

    public func receive(_ message: [String: Any]) {
        Task { await answer(message) }
    }

    /// The origin that asks, as its key is kept: only that page's own.
    private var origin: String? {
        guard let url = page?.url, let scheme = url.scheme, let host = url.host() else { return nil }
        return "\(scheme)://\(host.lowercased())\(url.port.map { ":\($0)" } ?? "")"
    }

    func answer(_ message: [String: Any]) async {
        guard let op = message["op"] as? String else { return }
        Self.log.debug("asked: \(op, privacy: .public)")
        var body: [String: Any] = ["type": op]
        if let id = message["id"] as? Int { body["id"] = id }

        switch op {
        case "status":
            body.merge(await standing()) { _, new in new }
        case "enable":
            body.merge(await enable()) { _, new in new }
        case "disable":
            if let origin { Self.system.forget(origin) }
            body.merge(await standing()) { _, new in new }
        case "keep":
            let ids = Set((message["ids"] as? [Any] ?? []).compactMap { $0 as? String })
            let server = message["server"] as? String
            await Self.system.withdraw { !ids.contains($0.id) && $0.server == server }
        case "settings":
            await Self.system.settings()
        default:
            body["type"] = "unknown"
            body["op"] = op
        }
        Self.log.notice("\(op, privacy: .public): \(body["status"] as? String ?? "done", privacy: .public)")
        await post(body)
    }

    /// `off`: never asked for this origin. `refused`: the person said no to
    /// the app, and only the system's settings change that.
    private func standing() async -> [String: Any] {
        let permission = await Self.system.permission()
        Self.log.debug("permission: \(String(describing: permission), privacy: .public)")
        switch permission {
        case .refused: return ["status": "refused"]
        case .unasked: return ["status": "off"]
        case .given:
            guard let origin, let key = Self.system.key(for: origin) else { return ["status": "off"] }
            return await address(key)
        }
    }

    private func enable() async -> [String: Any] {
        guard let origin else { return ["status": "failed", "reason": "There is no page to send them for."] }
        guard await Self.system.ask() else { return ["status": "refused"] }
        guard let key = Self.system.makeKey(for: origin) else {
            return ["status": "failed", "reason": "This device could not keep a key for them."]
        }
        return await address(key)
    }

    private func address(_ key: Data) async -> [String: Any] {
        do {
            let (token, env) = try await Self.system.register()
            return ["status": "on", "address": ["token": token, "key": key.base64EncodedString(), "env": env]]
        } catch {
            Self.log.error("register: \(error.localizedDescription, privacy: .public)")
            return ["status": "failed", "reason": error.localizedDescription]
        }
    }

    private func post(_ body: [String: Any]) async {
        guard let page, JSONSerialization.isValidJSONObject(body),
              let data = try? JSONSerialization.data(withJSONObject: body),
              let json = String(data: data, encoding: .utf8) else { return }
        _ = try? await page.evaluateJavaScript("window.dispatchEvent(new CustomEvent('shell:notifications', {detail: \(json)})); true")
    }

    public static let script = """
    (function() {
      if (window.shellNotifications) return;
      var next = 1, waiting = {};
      window.addEventListener("shell:notifications", function(e) {
        var said = e.detail || {}, done = waiting[said.id];
        if (!done) return;
        delete waiting[said.id];
        done(said);
      });
      function ask(op, more) {
        return new Promise(function(done) {
          var id = next++;
          waiting[id] = done;
          var message = {kind: "notifications", op: op, id: id};
          for (var name in more || {}) message[name] = more[name];
          window.webkit.messageHandlers.shell.postMessage(message);
        });
      }
      function standing(said) {
        var now = {status: said.status};
        if (said.address) now.address = said.address;
        if (said.reason) now.reason = said.reason;
        return now;
      }
      window.shellNotifications = {
        available: true,
        status: function() { return ask("status").then(standing); },
        enable: function() { return ask("enable").then(standing); },
        disable: function() { return ask("disable").then(standing); },
        keep: function(ids, options) { return ask("keep", {ids: ids || [], server: (options || {}).server || null}).then(function() {}); },
        settings: function() { return ask("settings").then(function() {}); }
      };
      document.documentElement.classList.add("shell-notifications");
    })();
    """
}

/// A notice on the device, as it is told apart from the others.
struct ShellShownNotice: Equatable, Sendable {
    var id: String
    var server: String?
}

enum ShellPermission: Sendable { case unasked, given, refused }

/// What the extension needs of the system.
@MainActor
protocol ShellNotificationSystem {
    func permission() async -> ShellPermission
    /// Ask the person, once; afterwards what they said.
    func ask() async -> Bool
    /// The device's token, in hex, and which of the push service's two
    /// sides it belongs to: `production` or `sandbox`.
    func register() async throws -> (token: String, env: String)
    func key(for origin: String) -> Data?
    func makeKey(for origin: String) -> Data?
    func forget(_ origin: String)
    func withdraw(_ which: @escaping @Sendable (ShellShownNotice) -> Bool) async
    func settings() async
}

struct NoNotifications: ShellNotificationSystem {
    struct Unavailable: LocalizedError { var errorDescription: String? { "This device takes no notifications from here." } }
    func permission() async -> ShellPermission { .refused }
    func ask() async -> Bool { false }
    func register() async throws -> (token: String, env: String) { throw Unavailable() }
    func key(for origin: String) -> Data? { nil }
    func makeKey(for origin: String) -> Data? { nil }
    func forget(_ origin: String) {}
    func withdraw(_ which: @escaping @Sendable (ShellShownNotice) -> Bool) async {}
    func settings() async {}
}

#if os(iOS)
/// The app's own notifications: one for the app, whatever page asks.
@MainActor
final class AppNotifications: ShellNotificationSystem {
    static let shared = AppNotifications()
    private let keys = NoticeKeys()
    private var waiting: [CheckedContinuation<String, any Error>] = []

    func permission() async -> ShellPermission {
        switch await UNUserNotificationCenter.current().notificationSettings().authorizationStatus {
        case .notDetermined: return .unasked
        case .denied: return .refused
        default: return .given
        }
    }

    func ask() async -> Bool {
        (try? await UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge])) ?? false
    }

    /// The push service answers when it can be reached and says nothing at
    /// all when it can't, so a page is not left waiting on it.
    private static let patience: Duration = .seconds(10)

    struct Unanswered: LocalizedError {
        var errorDescription: String? { "Apple's push service did not answer. Check the connection and try again." }
    }

    func register() async throws -> (token: String, env: String) {
        let limit = Task {
            try await Task.sleep(for: Self.patience)
            registered(.failure(Unanswered()))
        }
        defer { limit.cancel() }
        let token = try await withCheckedThrowingContinuation { (answer: CheckedContinuation<String, any Error>) in
            waiting.append(answer)
            // Asked every time: a token changes, and the system answers at
            // once with the one it has.
            UIApplication.shared.registerForRemoteNotifications()
        }
        return (token, Self.env)
    }

    func registered(_ result: Result<Data, any Error>) {
        let answers = waiting
        waiting = []
        for answer in answers { answer.resume(with: result.map { $0.map { String(format: "%02x", $0) }.joined() }) }
    }

    /// A build put on the device by Xcode talks to the sandbox and carries
    /// the profile that says so; one from TestFlight or the App Store
    /// carries none.
    static let env: String = {
        #if targetEnvironment(simulator)
        return "sandbox"
        #else
        guard let file = Bundle.main.url(forResource: "embedded", withExtension: "mobileprovision"),
              let data = try? Data(contentsOf: file), let text = String(data: data, encoding: .isoLatin1),
              let key = text.range(of: "<key>aps-environment</key>")
        else { return "production" }
        return text[key.upperBound...].prefix(60).contains("development") ? "sandbox" : "production"
        #endif
    }()

    func key(for origin: String) -> Data? { keys.key(for: origin) }
    func makeKey(for origin: String) -> Data? { keys.make(for: origin) }
    func forget(_ origin: String) { keys.forget(origin) }

    func withdraw(_ which: @escaping @Sendable (ShellShownNotice) -> Bool) async {
        let center = UNUserNotificationCenter.current()
        let ids = await center.deliveredNotifications().filter { shown in
            guard let shell = shown.request.content.userInfo["shell"] as? [String: Any], let id = shell["id"] as? String else { return false }
            return which(ShellShownNotice(id: id, server: shell["server"] as? String))
        }.map(\.request.identifier)
        if !ids.isEmpty { center.removeDeliveredNotifications(withIdentifiers: ids) }
    }

    func settings() async {
        if let url = URL(string: UIApplication.openNotificationSettingsURLString) { await UIApplication.shared.open(url) }
    }
}

/// The app's delegate, for an app that takes notifications:
///
///     @UIApplicationDelegateAdaptor private var notices: ShellNotificationDelegate
///
/// It hands the push service's answers to the extension, takes back what
/// the server says is over, and says what was pressed
/// (`ShellNotifications.pressed`).
open class ShellNotificationDelegate: NSObject, UIApplicationDelegate, UNUserNotificationCenterDelegate {
    open func application(_ application: UIApplication, didFinishLaunchingWithOptions options: [UIApplication.LaunchOptionsKey: Any]? = nil) -> Bool {
        UNUserNotificationCenter.current().delegate = self
        return true
    }

    open func application(_ application: UIApplication, didRegisterForRemoteNotificationsWithDeviceToken token: Data) {
        AppNotifications.shared.registered(.success(token))
    }

    open func application(_ application: UIApplication, didFailToRegisterForRemoteNotificationsWithError error: any Error) {
        AppNotifications.shared.registered(.failure(error))
    }

    /// What was sent under an id is over: gone from the lock screen, with
    /// the app never opened.
    open func application(_ application: UIApplication, didReceiveRemoteNotification info: [AnyHashable: Any], fetchCompletionHandler done: @escaping (UIBackgroundFetchResult) -> Void) {
        guard let ids = (info["shell"] as? [String: Any])?["withdraw"] as? [String], !ids.isEmpty else { return done(.noData) }
        Task {
            await AppNotifications.shared.withdraw { ids.contains($0.id) }
            done(.newData)
        }
    }

    open func userNotificationCenter(_ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse) async {
        guard let shell = response.notification.request.content.userInfo["shell"] as? [String: Any],
              let path = shell["path"] as? String else { return }
        ShellNotifications.pressed.send(.init(path: path, server: shell["server"] as? String))
    }

    /// With the app in front it is still shown, but not over the page it is
    /// about.
    open func userNotificationCenter(_ center: UNUserNotificationCenter, willPresent notification: UNNotification) async -> UNNotificationPresentationOptions {
        let shell = notification.request.content.userInfo["shell"] as? [String: Any]
        if let path = shell?["path"] as? String, ShellNotifications.showing?(path) == true { return [] }
        return [.banner, .list, .sound]
    }
}
#endif
