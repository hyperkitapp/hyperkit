import WebKit
import XCTest
@testable import Hyperkit

/// The bar says what the page says now. A live page changes a label or a
/// line of text in place, with nothing added or removed, and may be
/// changing elsewhere all the while (an answer being written).
@MainActor
final class LiveBarTests: XCTestCase {
    private func load() async throws -> ShellScreen {
        let screen = ShellScreen(origin: URL(string: "https://x.test")!)
        screen.webView.loadHTMLString("""
        <!doctype html><html><body>
        <header data-shell-chrome="header">
          <h1 data-shell-title>Thread</h1><p data-shell-subtitle>Moving</p>
          <button id="view" data-shell-item="inspector" data-shell-pane="/t/7/side" data-shell-label="First"></button>
          <button id="act" data-shell-item="action" data-shell-icon="gear" aria-label="Settings"></button>
        </header>
        <main><p id="answer">a</p></main>
        </body></html>
        """, baseURL: URL(string: "https://x.test/t/7")!)
        for _ in 0..<400 where screen.state?.header == nil { try await Task.sleep(for: .milliseconds(25)) }
        XCTAssertEqual(screen.state?.header?.views.map(\.label), ["First"])
        // Whatever the load itself still had to say.
        try await Task.sleep(for: .milliseconds(400))
        return screen
    }

    private func run(_ js: String, in screen: ShellScreen) async throws {
        _ = try await screen.webView.evaluateJavaScript(js + "; 1")
    }

    private func until(_ done: () -> Bool) async throws -> Bool {
        for _ in 0..<120 where !done() { try await Task.sleep(for: .milliseconds(25)) }
        return done()
    }

    func testALabelChangedInPlaceIsSaid() async throws {
        let screen = try await load()
        try await run("document.getElementById('view').setAttribute('data-shell-label', 'Second')", in: screen)
        let said = try await until { screen.state?.header?.views.map(\.label) == ["Second"] }
        XCTAssertTrue(said, "a view's label")

        try await run("document.getElementById('act').setAttribute('data-shell-icon', 'bell')", in: screen)
        let drawn = try await until { screen.state?.header?.trailing.first?.icon == "bell" }
        XCTAssertTrue(drawn, "an action's icon")
    }

    func testTextChangedInPlaceIsSaid() async throws {
        let screen = try await load()
        try await run("document.querySelector('[data-shell-subtitle]').firstChild.nodeValue = 'Working'", in: screen)
        let said = try await until { screen.state?.header?.subtitle == "Working" }
        XCTAssertTrue(said, "the line under the title")
    }

    func testAPageThatNeverRestsStillSaysIt() async throws {
        let screen = try await load()
        try await run("""
        // Not a timer of its own: those are slowed in a window off screen.
        var line = new MessageChannel(), last = 0;
        line.port1.onmessage = function () {
          if (Date.now() - last > 30) { last = Date.now(); document.getElementById('answer').appendChild(document.createElement('i')); }
          line.port2.postMessage(0);
        };
        line.port2.postMessage(0);
        document.getElementById('view').setAttribute('data-shell-label', 'Second')
        """, in: screen)
        let said = try await until { screen.state?.header?.views.map(\.label) == ["Second"] }
        XCTAssertTrue(said, "while the rest of the page goes on changing")
    }

    func testTextElsewhereAsksNothingOfTheBar() async throws {
        let screen = try await load()
        var states = 0
        screen.onEvent = { _, event in if case .state = event { states += 1 } }
        try await run("document.getElementById('answer').firstChild.nodeValue = 'b'", in: screen)
        try await Task.sleep(for: .milliseconds(700))
        XCTAssertEqual(states, 0)
    }
}
