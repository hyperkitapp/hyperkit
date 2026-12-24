#if os(macOS)
import AppKit
import Testing
@testable import Hyperkit

@MainActor
struct TitlebarDoubleClickTests {
    @Test func `the person's own setting says what a double click does`() {
        #expect(TitlebarDoubleClick.action(for: nil) == .zoom)
        #expect(TitlebarDoubleClick.action(for: "Maximize") == .zoom)
        #expect(TitlebarDoubleClick.action(for: "Fill") == .zoom)
        #expect(TitlebarDoubleClick.action(for: "Minimize") == .minimize)
        #expect(TitlebarDoubleClick.action(for: "None") == .nothing)
    }

    @Test func `only the bar over the page counts, not the page nor the window's buttons`() throws {
        let window = NSWindow(contentRect: NSRect(x: 0, y: 0, width: 800, height: 500),
                              styleMask: [.titled, .closable, .resizable, .fullSizeContentView],
                              backing: .buffered, defer: true)
        window.isReleasedWhenClosed = false
        window.contentView = NSView()
        let bar = window.frame.height - window.contentLayoutRect.maxY
        #expect(bar > 0)
        #expect(!TitlebarDoubleClick.fellThrough(at: NSPoint(x: 400, y: 200), in: window))
        let close = try #require(window.standardWindowButton(.closeButton))
        let middle = close.convert(NSPoint(x: close.bounds.midX, y: close.bounds.midY), to: nil)
        #expect(!TitlebarDoubleClick.fellThrough(at: middle, in: window))
    }
}
#endif
