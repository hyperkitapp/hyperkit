import WebKit
import XCTest
@testable import Hyperkit

/// What the page does when the person asks for its top (`ShellScreen.scrollToTop`).
@MainActor
final class ScrollToTopTests: XCTestCase {
    private func load(_ body: String) async throws -> ShellScreen {
        let screen = ShellScreen(origin: URL(string: "https://example.test")!)
        screen.webView.frame = CGRect(x: 0, y: 0, width: 390, height: 700)
        screen.webView.loadHTMLString("""
        <!doctype html><html><head><meta name="viewport" content="width=device-width">
        <style>html,body{margin:0}.long{height:4000px}.own{height:100vh;overflow-y:auto}</style></head>
        <body>\(body)<script>window.told=[];addEventListener("shell:top",e=>told.push(e.target.id||"page"))</script></body></html>
        """, baseURL: URL(string: "https://example.test/")!)
        for _ in 0..<200 {
            if (try? await screen.webView.evaluateJavaScript("typeof told + typeof __lvShellTop")) as? String == "objectfunction" { return screen }
            try await Task.sleep(for: .milliseconds(25))
        }
        XCTFail("the page did not load")
        return screen
    }

    /// Asks, with the glide taken out: a test's window draws no frames.
    private func ask(_ screen: ShellScreen, after setup: String, read: String) async throws -> String? {
        try await screen.webView.evaluateJavaScript("""
        (() => { const go = Element.prototype.scrollTo
          Element.prototype.scrollTo = function(o) { go.call(this, {top: o.top, behavior: "instant"}) }
          \(setup); __lvShellTop(); return [\(read), told.join()].join("|") })()
        """) as? String
    }

    func testTheDocumentOrTheElementThatScrollsGoesToItsTop() async throws {
        let page = try await load(#"<div class="long"></div>"#)
        let whole = try await ask(page, after: "document.scrollingElement.scrollTop = 900", read: "document.scrollingElement.scrollTop")
        XCTAssertEqual(whole, "0|page")

        let inner = try await load(#"<div class="own" id="list"><div class="long"></div></div>"#)
        let own = try await ask(inner, after: "list.scrollTop = 900", read: "list.scrollTop")
        XCTAssertEqual(own, "0|list")
        // Already there: nothing moves and nothing is told.
        let still = try await ask(inner, after: "told.length = 0", read: "list.scrollTop")
        XCTAssertEqual(still, "0|")
    }

    /// The page's list, not a box inside it that has a scroll of its own.
    func testTheOutermostThatScrolledGoes() async throws {
        let screen = try await load(#"<div class="own" id="list"><div style="height:900px"></div><div class="own" id="box"><div class="long"></div></div></div>"#)
        let got = try await ask(screen, after: "list.scrollTop = 900; box.scrollTop = 300", read: "list.scrollTop + '/' + box.scrollTop")
        XCTAssertEqual(got, "0/300|list")
    }

    func testAPageCanPreventIt() async throws {
        let screen = try await load(#"<div class="own" id="list"><div class="long"></div></div>"#)
        let got = try await ask(screen, after: "list.scrollTop = 900; addEventListener('shell:top', e => e.preventDefault())", read: "list.scrollTop")
        XCTAssertEqual(got, "900|list")
    }
}
