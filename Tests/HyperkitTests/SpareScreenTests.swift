import Network
import WebKit
import XCTest
@testable import Hyperkit

/// A page picked in a phone's list for the first time is gone to by a screen
/// kept ready, over the connection it has.
@MainActor
final class SpareScreenTests: XCTestCase {
    /// Pages that go to each other in place, as a live page's links do; a
    /// document takes its time. `/stuck` is never reached in place.
    private final class Site: @unchecked Sendable {
        private let queue = DispatchQueue(label: "site")
        private var listener: NWListener?
        private var asked: [String: Int] = [:]
        let port = UInt16.random(in: 42_000..<48_000)

        func start() throws {
            let listener = try NWListener(using: .tcp, on: NWEndpoint.Port(rawValue: port)!)
            listener.newConnectionHandler = { [weak self] connection in
                guard let self else { return }
                connection.start(queue: self.queue)
                connection.receive(minimumIncompleteLength: 1, maximumLength: 65_536) { data, _, _, _ in
                    let line = String(decoding: data ?? Data(), as: UTF8.self).prefix { $0 != "\r" }
                    let path = line.split(separator: " ").dropFirst().first.map(String.init) ?? "?"
                    self.asked[path, default: 0] += 1
                    let page = """
                    <!doctype html><html><body><header data-shell-chrome="header"><h1 data-shell-title>\(path)</h1></header>
                    <aside data-shell-sidebar data-shell-drawer="/list"></aside><main>\(path)</main><script>
                    const say = (on, kind) => dispatchEvent(new CustomEvent("phx:page-loading-" + (on ? "start" : "stop"), {detail: {kind}}));
                    addEventListener("click", e => {
                      const a = e.target.closest("a[data-phx-link=redirect]"); if (!a) return;
                      e.preventDefault(); say(true, "redirect");
                      const to = new URL(a.href).pathname; if (to === "/stuck") return;
                      setTimeout(() => { history.pushState({}, "", to);
                        document.querySelector("h1").textContent = document.querySelector("main").textContent = to; say(false, "redirect") }, 60) })
                    </script></body></html>
                    """
                    let answer = "HTTP/1.1 200 OK\r\nContent-Type: text/html\r\nContent-Length: \(page.utf8.count)\r\nConnection: close\r\n\r\n\(page)"
                    self.queue.asyncAfter(deadline: .now() + .milliseconds(300)) {
                        connection.send(content: Data(answer.utf8), completion: .contentProcessed { _ in connection.cancel() })
                    }
                }
            }
            listener.start(queue: queue)
            self.listener = listener
        }

        func stop() { listener?.cancel() }
        func count(_ path: String) -> Int { queue.sync { asked[path] ?? 0 } }
    }

    private var site: Site!
    private var origin: URL!
    private var model: ShellStackModel!
    private var drawer: ShellScreen!

    override func setUp() async throws {
        site = Site()
        try site.start()
        origin = URL(string: "http://localhost:\(site.port)")!
        ShellStackModel.spareDelay = .milliseconds(50)
        model = ShellStackModel(origin: origin)
        model.wideLayout = false
        model.start()
        try await until("the page") { self.model.root.arrived }
        drawer = ShellScreen(origin: origin)
        drawer.navigationPolicy = { _ in true }
        drawer.onEvent = model.root.onEvent
        model.lanes[0].drawer = drawer
        drawer.load(url("/list"))
        try await until("a spare") { self.model.spare?.canSetOut == true }
    }

    override func tearDown() async throws {
        model.stop()
        site.stop()
        ShellStackModel.spareDelay = .milliseconds(300)
        ShellStackModel.spareLimit = .seconds(2)
    }

    private func url(_ path: String) -> URL { origin.appending(path: path) }

    private func until(_ what: String, seconds: Double = 8, _ done: () -> Bool) async throws {
        for _ in 0..<Int(seconds * 100) where !done() { try await Task.sleep(for: .milliseconds(10)) }
        XCTAssertTrue(done(), what)
    }

    private func pick(_ path: String) async throws {
        let was = model.root
        drawer.onEvent?(drawer, .navigate(url(path), .push, nil))
        try await until("shown") { self.model.root !== was }
    }

    private func at(_ screen: ShellScreen) -> String? { screen.state.flatMap { URL(string: $0.url)?.path } }

    private func words() async throws -> String? {
        try await model.root.webView.evaluateJavaScript("document.querySelector('main').textContent") as? String
    }

    func testAPagePickedIsGoneToWithNoDocumentAndAnotherSpareIsMade() async throws {
        for path in ["/one", "/two"] {
            let spare = model.spare
            try await pick(path)
            XCTAssertTrue(model.root === spare)
            XCTAssertEqual(at(model.root), path, "shown only once it is the page picked")
            let words = try await words()
            XCTAssertEqual(words, path)
            XCTAssertEqual(site.count(path), 0)
            XCTAssertFalse(model.root.offstage)
            try await until("another") { self.model.spare?.canSetOut == true }
        }
        // The one left is kept, as ever.
        let first = model.lanes[0].kept.last
        try await pick("/one")
        XCTAssertTrue(model.root === first)
    }

    func testAFingerThatScrollsOverRowsEndsOnTheOneTapped() async throws {
        let spare = model.spare
        for path in ["/one", "/two", "/three"] { drawer.onEvent?(drawer, .prewarm(url(path))) }
        XCTAssertTrue(model.prewarmed?.screen === spare)
        XCTAssertEqual(at(model.lanes[0].root), "/", "a finger down shows nothing")
        try await pick("/three")
        XCTAssertTrue(model.root === spare)
        XCTAssertEqual(at(model.root), "/three")
        // Another page than the one the finger was on.
        try await until("another") { self.model.spare?.canSetOut == true }
        drawer.onEvent?(drawer, .prewarm(url("/four")))
        try await pick("/five")
        XCTAssertEqual(at(model.root), "/five")
    }

    func testAPageNotReachedInPlaceIsLoaded() async throws {
        ShellStackModel.spareLimit = .milliseconds(300)
        try await pick("/stuck")
        try await until("loaded") { self.at(model.root) == "/stuck" }
        XCTAssertEqual(site.count("/stuck"), 1)
    }

    func testShortOfMemoryThereIsNoneUntilTheListIsOpened() async throws {
        model.releaseKept()
        XCTAssertNil(model.spare)
        drawer.receive(["kind": "state", "url": url("/list").absoluteString, "values": [:], "tabs": [], "height": 10])
        try await Task.sleep(for: .milliseconds(300))
        XCTAssertNil(model.spare)
    }
}
