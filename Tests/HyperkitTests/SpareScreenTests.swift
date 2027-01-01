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
                    <div id="p" data-shell-present="\(path.contains("sheet") || path == "/head" ? "sheet" : path.contains("popover") ? "popover" : "")"></div><main>\(path)</main><script>
                    const say = (on, kind) => dispatchEvent(new CustomEvent("phx:page-loading-" + (on ? "start" : "stop"), {detail: {kind}}));
                    addEventListener("click", e => {
                      const a = e.target.closest("a[data-phx-link=redirect]"); if (!a) return;
                      e.preventDefault(); say(true, "redirect");
                      let to = new URL(a.href).pathname; if (to === "/moved") to = "/elsewhere"; if (to === "/stuck") return;
                      // As LiveView does: it says it has stopped, then puts the page in.
                      setTimeout(() => { document.querySelector("h1").textContent = document.querySelector("main").textContent = "";
                        document.querySelector("#p").dataset.shellPresent = ""; history.pushState({}, "", to); say(false, "redirect");
                        document.querySelector("h1").textContent = document.querySelector("main").textContent = to;
                        document.querySelector("#p").dataset.shellPresent = to.includes("sheet") ? "sheet" : to.includes("popover") ? "popover" : "" }, 60) })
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
            XCTAssertEqual(model.root.state?.header?.title, path, "and said whole, never the empty page before it")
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

    /// The rule every way in is held to: what a person asked for is on its way
    /// on screen at once, its page comes in about a round trip (60 ms here; a
    /// document takes 300), and the page the spare waited on is never seen.
    func testEveryWayInAnswersAtOnceAndBringsItsPageInARoundTrip() async throws {
        for wide in [false, true] {
            model.wideLayout = wide
            if wide { model.lanes[0].drawer = drawer }
            for how in [ShellPresentation.push, .sheet, .popover] {
                let path = "/\(how.rawValue)\(wide)"
                try await until("a spare for \(path)") { self.model.spare?.canSetOut == true }
                let from = model.visible.path.last ?? model.root, began = ContinuousClock.now
                from.onEvent?(from, .navigate(url(path), how, nil))
                // In the same turn of the run loop: nothing was waited for.
                let shown = try XCTUnwrap(how == .push ? model.visible.path.last : how == .sheet ? model.sheet : model.popover)
                XCTAssertNil(shown.state, "a new screen, its page on its way")
                XCTAssertNotNil(shown.leaving, "the old page is out of sight")
                try await until("came") { shown.state != nil }
                let took = ContinuousClock.now - began
                XCTAssertEqual(at(shown), path)
                XCTAssertNil(shown.leaving)
                XCTAssertEqual(site.count(path), 0, "no document: \(path), \(shown.webView.url?.path ?? "-")")
                XCTAssertLessThan(took, .milliseconds(250), path)
                XCTAssertEqual(shown.chromeInset, how == .push ? model.chromeInset : 0)
                model.dismissTop()
            }
        }
    }

    /// Some pages say they are a sheet only in the document they are served in.
    func testASheetThatDoesNotSaySoIsAskedForAsADocument() async throws {
        for early in [false, true] {
            try await until("a spare") { self.model.spare?.canSetOut == true }
            let had = site.count("/head")
            if early {
                model.root.onEvent?(model.root, .prewarm(url("/head")))
                try await until("come") { self.model.prewarmed?.screen.state != nil }
            }
            model.root.onEvent?(model.root, .navigate(url("/head"), .sheet, nil))
            let sheet = try XCTUnwrap(model.sheet)
            try await until("said") { sheet.state?.present == "sheet" }
            XCTAssertTrue(model.sheet === sheet, "it is no landing")
            XCTAssertEqual(site.count("/head"), had + 1)
            XCTAssertEqual(at(model.root), "/")
            model.dismissTop()
        }
    }

    /// A page that takes its time does not hold the screen still.
    func testARowPickedMovesTheScreenThoughItsPageIsSlow() async throws {
        let was = model.root, began = ContinuousClock.now
        drawer.onEvent?(drawer, .navigate(url("/stuck"), .push, nil))
        try await until("moved") { self.model.root !== was }
        XCTAssertLessThan(ContinuousClock.now - began, .milliseconds(450))
        XCTAssertNil(model.root.state)
        XCTAssertNotNil(model.root.leaving, "the old page is out of sight")
    }

    /// Where the server takes it is where it is.
    func testAPageSentElsewhereIsThatPage() async throws {
        try await pick("/moved")
        XCTAssertEqual(at(model.root), "/elsewhere")
        XCTAssertEqual(site.count("/moved"), 0)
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

    func testShortOfMemoryThereIsNoneUntilTheListIsOpenedOrTheAppComesBack() async throws {
        model.releaseKept()
        XCTAssertNil(model.spare)
        drawer.receive(["kind": "state", "url": url("/list").absoluteString, "values": [:], "tabs": [], "height": 10])
        try await Task.sleep(for: .milliseconds(300))
        XCTAssertNil(model.spare)
        model.setSuspended(true)
        model.setSuspended(false)
        try await until("one again") { self.model.spare != nil }
    }
}
