import Network
import WebKit
import XCTest
@testable import Hyperkit

/// Screens that failed for want of the server come back once it answers,
/// whichever of them it answers first, against a real server on this
/// machine that is up or not.
@MainActor
final class PaneRecoveryTests: XCTestCase {
    /// Answers every request with a page; counts them by path.
    private final class Site: @unchecked Sendable {
        private let queue = DispatchQueue(label: "site")
        private var listener: NWListener?
        private var asked: [String: Int] = [:]
        let port: UInt16
        init(port: UInt16) { self.port = port }

        func start() throws {
            let options = NWParameters.tcp
            options.allowLocalEndpointReuse = true
            let listener = try NWListener(using: options, on: NWEndpoint.Port(rawValue: port)!)
            listener.newConnectionHandler = { [weak self] connection in
                guard let self else { return }
                connection.start(queue: self.queue)
                connection.receive(minimumIncompleteLength: 1, maximumLength: 65_536) { data, _, _, _ in
                    let line = String(decoding: data ?? Data(), as: UTF8.self).prefix { $0 != "\r" }
                    let path = line.split(separator: " ").dropFirst().first.map(String.init) ?? "?"
                    self.asked[path, default: 0] += 1
                    // As the page a window is about names the ones beside it.
                    let panes = path == "/" ? "<aside data-shell-sidebar data-shell-pane=\"/list\"></aside><aside data-shell-inspector data-shell-pane=\"/side\"></aside>" : ""
                    let page = "<!doctype html><html><body><header data-shell-chrome=\"header\"><h1 data-shell-title>\(path)</h1></header>\(panes)<main>ok</main></body></html>"
                    let answer = "HTTP/1.1 200 OK\r\nContent-Type: text/html\r\nContent-Length: \(page.utf8.count)\r\nConnection: close\r\n\r\n\(page)"
                    connection.send(content: Data(answer.utf8), completion: .contentProcessed { _ in connection.cancel() })
                }
            }
            listener.start(queue: queue)
            self.listener = listener
        }

        func stop() { listener?.cancel(); listener = nil }
        func count(_ path: String) -> Int { queue.sync { asked[path] ?? 0 } }
    }

    private var site: Site!
    private var origin: URL!

    override func setUp() async throws {
        let port = UInt16.random(in: 42_000..<48_000)
        site = Site(port: port)
        origin = URL(string: "http://localhost:\(port)")!
        // No screen asks by itself unless a test says so.
        ShellStackModel.patience = .seconds(600)
    }

    override func tearDown() async throws {
        site.stop()
        ShellStackModel.patience = .seconds(3)
    }

    private func until(_ what: String, seconds: Double = 12, _ done: () -> Bool) async throws {
        for _ in 0..<Int(seconds * 40) where !done() { try await Task.sleep(for: .milliseconds(25)) }
        XCTAssertTrue(done(), what)
    }

    private func model() -> ShellStackModel {
        let model = ShellStackModel(origin: origin)
        // The network's own news is not what is tested.
        model.pathMonitor?.cancel()
        return model
    }

    private func screen(_ path: String) -> ShellScreen {
        let screen = ShellScreen(origin: origin)
        screen.navigationPolicy = { _ in true }
        screen.load(origin.appending(path: path))
        return screen
    }

    func testOnePageThatLoadsBringsBackThePanesBesideIt() async throws {
        let model = model()
        defer { model.stop() }
        model.start()
        let drawer = screen("list"), inspector = screen("side")
        model.lanes[0].drawer = drawer
        model.lanes[0].inspector = inspector
        try await until("all three failed") {
            [model.root, drawer, inspector].allSatisfy { $0.loadFailure == .unreachable && $0.awaitsServer }
        }

        try site.start()
        try await Task.sleep(for: .milliseconds(2_100))
        XCTAssertEqual(site.count("/list"), 0, "nothing asks before something is answered")
        model.root.retry()
        try await until("the panes came back with it") {
            [model.root, drawer, inspector].allSatisfy { $0.loadFailure == nil && $0.state != nil }
        }
        XCTAssertEqual(site.count("/list"), 1)
        XCTAssertEqual(site.count("/side"), 1)
    }

    func testAnotherWindowBringsThemBackToo() async throws {
        let one = model(), other = model()
        defer { one.stop(); other.stop() }
        one.start()
        try await until("failed") { one.root.awaitsServer }
        try site.start()
        try await Task.sleep(for: .milliseconds(2_100))
        other.start()
        try await until("back") { one.root.loadFailure == nil && one.root.state != nil }
    }

    func testAPageThatReloadedItselfIntoTheFailureComesBack() async throws {
        try site.start()
        let model = model()
        defer { model.stop() }
        let drawer = screen("list")
        model.lanes[0].drawer = drawer
        try await until("it was there") { drawer.state != nil }
        site.stop()
        try await Task.sleep(for: .milliseconds(300))
        // As a live page does when its socket cannot join again.
        _ = try? await drawer.webView.evaluateJavaScript("location.reload(); 1")
        try await until("failed") { drawer.awaitsServer }
        try site.start()
        model.start()
        try await until("back") { drawer.loadFailure == nil && !drawer.documentPending }
    }

    func testWithEveryScreenFailedOneAsksUntilTheServerIsBack() async throws {
        ShellStackModel.patience = .milliseconds(2_200)
        let model = model()
        defer { model.stop() }
        model.start()
        let drawer = screen("list")
        model.lanes[0].drawer = drawer
        try await until("both failed") { model.root.awaitsServer && drawer.awaitsServer }
        // Two tries that find nobody leave the failure standing.
        var blinks = 0
        let watch = model.root.$loadFailure.dropFirst().sink { if $0 == nil { blinks += 1 } }
        let arrived = model.root.arrived
        try await Task.sleep(for: .milliseconds(5_000))
        XCTAssertEqual(blinks, 0)
        XCTAssertEqual(model.root.arrived, arrived)
        watch.cancel()
        try site.start()
        try await until("both came back, nobody pressing") {
            [model.root, drawer].allSatisfy { $0.loadFailure == nil && $0.state != nil }
        }
    }

    func testAScreenIsNotTriedAgainAndAgain() async throws {
        let model = model()
        defer { model.stop() }
        let drawer = screen("list")
        model.lanes[0].drawer = drawer
        try await until("failed") { drawer.awaitsServer }
        try site.start()
        for _ in 0..<20 { ShellStackModel.serverAnswered(origin) }
        try await until("back") { drawer.state != nil }
        XCTAssertEqual(site.count("/list"), 1)
    }
}
