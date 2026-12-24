#if os(macOS)
import AppKit
import SwiftUI

/// A double click on a window's bar does what the person set in System
/// Settings (zoom, unless they said otherwise), anywhere along it.
///
/// The page and the sidebar run under the toolbar, so only the toolbar's own
/// items stood between a click there and them: beside the items the click
/// went through the glass to the web view, and the window stayed as it was.
struct TitlebarDoubleClick: NSViewRepresentable {
    enum Action: Equatable { case zoom, minimize, nothing }

    /// What System Settings says a double click on a title bar does
    /// (Desktop & Dock). Unset is the system's own default.
    static func action(for setting: String?) -> Action {
        switch setting {
        case "Minimize": .minimize
        case "None": .nothing
        default: .zoom
        }
    }

    /// Whether a point (in the window) is on the bar and reached what lies
    /// under it. What is the bar's own (an item, the window's buttons, the
    /// room between items the toolbar keeps) the system answers already.
    static func fellThrough(at point: NSPoint, in window: NSWindow) -> Bool {
        guard !window.styleMask.contains(.fullScreen),
              point.y > window.contentLayoutRect.maxY, point.y <= window.frame.height,
              let content = window.contentView,
              let hit = (content.superview ?? content).hitTest(point)
        else { return false }
        return hit.isDescendant(of: content)
    }

    final class Probe: NSView {
        private var monitor: Any?
        private var pressed = false

        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            if let monitor { NSEvent.removeMonitor(monitor) }
            monitor = nil
            guard window != nil else { return }
            monitor = NSEvent.addLocalMonitorForEvents(matching: [.leftMouseDown, .leftMouseUp]) { [weak self] event in
                MainActor.assumeIsolated { self?.took(event) == true } ? nil : event
            }
        }

        /// The second press is kept from the page, which would select a word
        /// with it; the window answers as it is let go, as the system's does.
        private func took(_ event: NSEvent) -> Bool {
            guard let window, event.window === window else { return false }
            if event.type == .leftMouseDown {
                pressed = event.clickCount == 2 && TitlebarDoubleClick.fellThrough(at: event.locationInWindow, in: window)
                return pressed
            }
            guard pressed else { return false }
            pressed = false
            switch TitlebarDoubleClick.action(for: UserDefaults.standard.string(forKey: "AppleActionOnDoubleClick")) {
            case .zoom: window.performZoom(nil)
            case .minimize: window.performMiniaturize(nil)
            case .nothing: break
            }
            return true
        }

        deinit {
            if let monitor { NSEvent.removeMonitor(monitor) }
        }
    }

    func makeNSView(context: Context) -> Probe { Probe() }
    func updateNSView(_ view: Probe, context: Context) {}
}
#endif
