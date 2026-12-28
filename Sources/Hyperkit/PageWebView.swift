#if os(macOS)
import AppKit
import WebKit

/// The web view of a screen on a Mac.
final class PageWebView: WKWebView {
    /// Files dropped from another app: the person goes on here, so the
    /// window comes to the front, as a click in it would bring it. AppKit
    /// leaves the other app in front, and what was typed next went there.
    override func performDragOperation(_ sender: any NSDraggingInfo) -> Bool {
        let taken = super.performDragOperation(sender)
        if Self.comesForward(taken: taken, from: sender.draggingSource) {
            NSApp.activate()
            window?.makeKeyAndOrderFront(nil)
        }
        return taken
    }

    /// AppKit names the source of a drag only when it began in this app.
    static func comesForward(taken: Bool, from source: Any?) -> Bool { taken && source == nil }
}
#endif
