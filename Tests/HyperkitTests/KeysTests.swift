#if os(macOS)
import AppKit
import Testing
import WebKit
@testable import Hyperkit

/// Which of a window's pages what is typed goes to.
@MainActor
struct KeysTests {
    private func pane(_ screen: ShellScreen, in window: NSWindow) {
        screen.webView.frame = NSRect(x: 0, y: 0, width: 200, height: 200)
        window.contentView?.addSubview(screen.webView)
    }

    private func loaded(_ screen: ShellScreen) async throws {
        // A screen loads only what its app allows.
        screen.navigationPolicy = { _ in true }
        screen.webView.loadHTMLString("""
        <textarea></textarea>
        <script>
          // By itself, as a page answering a message does: what a test
          // evaluates counts as a press.
          setInterval(function () {
            if (!window.go) return;
            window.go = false;
            document.querySelector("textarea").focus();
          }, 50);
        </script>
        """, baseURL: URL(string: "https://x.test/"))
        // `isLoading` is still false just after the call: wait for the field.
        for _ in 0..<500 {
            let up = try? await screen.webView.evaluateJavaScript("!!document.querySelector('textarea')") as? Bool
            if up == true { return }
            try await Task.sleep(for: .milliseconds(20))
        }
        Issue.record("the page never loaded")
    }

    private func until(_ done: () -> Bool) async throws -> Bool {
        for _ in 0..<100 where !done() { try await Task.sleep(for: .milliseconds(20)) }
        return done()
    }

    @Test func `a page that focuses its field takes the keys from the other pane`() async throws {
        let window = NSWindow(contentRect: NSRect(x: -3000, y: -3000, width: 400, height: 200),
                              styleMask: [.titled], backing: .buffered, defer: false)
        window.isReleasedWhenClosed = false
        window.contentView = NSView()
        let sidebar = ShellScreen(), main = ShellScreen()
        pane(sidebar, in: window)
        pane(main, in: window)
        window.orderBack(nil)
        defer { window.close() }
        try await loaded(sidebar)
        try await loaded(main)
        window.makeFirstResponder(sidebar.webView)
        #expect(window.firstResponder === sidebar.webView)

        _ = try await main.webView.evaluateJavaScript("window.go = true; 1")
        #expect(try await until { window.firstResponder === main.webView })
    }

    @Test func `only files taken from another app bring the window forward`() {
        #expect(PageWebView.comesForward(taken: true, from: nil))
        #expect(!PageWebView.comesForward(taken: false, from: nil))
        #expect(!PageWebView.comesForward(taken: true, from: NSView()))
    }
}
#endif
