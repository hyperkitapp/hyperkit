import CryptoKit
import HyperkitNotices
import WebKit
import XCTest
@testable import Hyperkit

/// The system's side of notifications, played.
@MainActor
final class FakeNotifications: ShellNotificationSystem {
    var permissionNow = ShellPermission.unasked
    var says = true
    var registers: Result<String, any Error> = .success("ab12")
    var keys: [String: Data] = [:]
    var shown: [ShellShownNotice] = []

    func permission() async -> ShellPermission { permissionNow }
    func ask() async -> Bool {
        permissionNow = says ? .given : .refused
        return says
    }
    func register() async throws -> (token: String, env: String) { (try registers.get(), "sandbox") }
    func key(for origin: String) -> Data? { keys[origin] }
    func makeKey(for origin: String) -> Data? {
        keys[origin] = keys[origin] ?? Data(repeating: 7, count: 32)
        return keys[origin]
    }
    func forget(_ origin: String) { keys[origin] = nil }
    func withdraw(_ which: @escaping @Sendable (ShellShownNotice) -> Bool) async { shown.removeAll(where: which) }
    func settings() async {}
}

@MainActor
final class NotificationsTests: XCTestCase {
    private func screen(_ system: FakeNotifications, at url: String = "https://x.test:8443/a") async throws -> ShellScreen {
        ShellNotifications.system = system
        let screen = ShellScreen(origin: URL(string: "https://x.test:8443")!, extensions: [ShellNotifications.self])
        screen.webView.loadHTMLString("<!doctype html><html><body>hi</body></html>", baseURL: URL(string: url)!)
        for _ in 0..<200 where screen.state == nil { try await Task.sleep(for: .milliseconds(25)) }
        return screen
    }

    private func ask(_ screen: ShellScreen, _ call: String) async throws -> [String: Any] {
        let said = try await screen.webView.callAsyncJavaScript(
            "return JSON.stringify((await window.shellNotifications.\(call)) || {})", contentWorld: .page) as? String
        return try XCTUnwrap(JSONSerialization.jsonObject(with: Data((said ?? "").utf8)) as? [String: Any])
    }

    func testAPageIsGivenWhereToSendAndItsOwnKeyOnceThePersonSaysYes() async throws {
        let system = FakeNotifications()
        let screen = try await screen(system)
        var said = try await ask(screen, "status()")
        XCTAssertEqual(said["status"] as? String, "off", "nothing is asked of the person by looking")
        XCTAssertNil(said["address"])

        said = try await ask(screen, "enable()")
        XCTAssertEqual(said["status"] as? String, "on")
        let address = try XCTUnwrap(said["address"] as? [String: String])
        XCTAssertEqual(address, ["token": "ab12", "env": "sandbox", "key": Data(repeating: 7, count: 32).base64EncodedString()])
        XCTAssertEqual(Array(system.keys.keys), ["https://x.test:8443"], "the key is that origin's")

        said = try await ask(screen, "status()")
        XCTAssertEqual(said["address"] as? [String: String], address, "asked again, the same")

        said = try await ask(screen, "disable()")
        XCTAssertEqual(said["status"] as? String, "off")
        XCTAssertTrue(system.keys.isEmpty)
    }

    func testRefusedAndFailedAreSaid() async throws {
        let system = FakeNotifications()
        system.says = false
        let screen = try await screen(system)
        var said = try await ask(screen, "enable()")
        XCTAssertEqual(said["status"] as? String, "refused")
        XCTAssertTrue(system.keys.isEmpty, "no key for what may not be shown")

        system.permissionNow = .given
        system.says = true
        system.registers = .failure(NoNotifications.Unavailable())
        said = try await ask(screen, "enable()")
        XCTAssertEqual(said["status"] as? String, "failed")
        XCTAssertNotNil(said["reason"])
    }

    func testAPageKeepsWhatIsStillSoAndNoOtherServersAreTouched() async throws {
        let system = FakeNotifications()
        system.shown = [.init(id: "1", server: "a"), .init(id: "2", server: "a"), .init(id: "3", server: "b")]
        let screen = try await screen(system)
        _ = try await ask(screen, "keep(['2'], {server: 'a'})")
        XCTAssertEqual(system.shown.map(\.id), ["2", "3"])
    }

    func testOnlyAnAppThatNamesItsKeychainGroupOffersThem() {
        XCTAssertTrue(ShellExtensions.builtIn.contains { $0.kind == "notifications" })
        XCTAssertFalse(ShellNotifications.available(in: Bundle(for: Self.self)))
    }

    func testANoticeIsOpenedOnlyByItsKeyAndUnderItsOwnId() throws {
        let key = SymmetricKey(size: .bits256)
        let raw = key.withUnsafeBytes { Data($0) }
        // Filled up with spaces, as a server may to hide its length.
        let words = Data(#"{"title":"Docs","body":"Which color?","path":"/a","more":1}      "#.utf8)
        let box = try XCTUnwrap(AES.GCM.seal(words, using: key, authenticating: Data("n1".utf8)).combined)
        let other = Data(repeating: 1, count: 32)

        XCTAssertEqual(SealedNotice.open(box, id: "n1", keys: [other, raw]), SealedNotice(title: "Docs", body: "Which color?", path: "/a"))
        XCTAssertNil(SealedNotice.open(box, id: "n2", keys: [raw]))
        XCTAssertNil(SealedNotice.open(box, id: "n1", keys: [other]))
        XCTAssertNil(SealedNotice.open(Data("x".utf8), id: "n1", keys: [raw]))
    }

    func testWhatWasPressedLeadsOnlyToItsOwnServer() {
        let origin = URL(string: "https://x.test:8443")!
        XCTAssertEqual(ShellNotifications.Pressed(path: "/agents/7").url(on: origin)?.absoluteString, "https://x.test:8443/agents/7")
        XCTAssertNil(ShellNotifications.Pressed(path: "https://evil.test/").url(on: origin))
        XCTAssertNil(ShellNotifications.Pressed(path: "//evil.test/").url(on: origin))
    }
}
