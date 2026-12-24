#if os(iOS)
import SwiftUI
import UIKit

/// The ways a person asks a page for its top: a tap on the status bar, as
/// everywhere on iOS, and a double tap on the bar under it.
///
/// The system's own status bar tap does nothing here. It scrolls a window's
/// one scroll view that takes it and gives up when there are several, and a
/// stack keeps many web views alive; and a page that scrolls inside an
/// element of its own gives it a web view already at its top. So one view
/// takes the tap for the screen in view, and the page is asked
/// (`ShellScreen.scrollToTop`).
struct ScrollToTop: UIViewRepresentable {
    let screen: ShellScreen

    func makeUIView(context: Context) -> Taker { Taker() }
    func updateUIView(_ view: Taker, context: Context) { view.screen = screen }
    static func dismantleUIView(_ view: Taker, coordinator: ()) { view.leaveBar() }

    /// A scroll view a point from its top, so the system finds something to
    /// scroll, that never scrolls.
    final class Taker: UIScrollView, UIScrollViewDelegate, UIGestureRecognizerDelegate {
        weak var screen: ShellScreen?
        private weak var bar: UINavigationBar?
        private lazy var twice: UITapGestureRecognizer = {
            let twice = UITapGestureRecognizer(target: self, action: #selector(tapped))
            twice.numberOfTapsRequired = 2
            // The bar's own buttons and title answer a tap as fast as before.
            twice.cancelsTouchesInView = false
            twice.delaysTouchesEnded = false
            twice.delegate = self
            return twice
        }()

        init() {
            super.init(frame: .zero)
            delegate = self
            contentInsetAdjustmentBehavior = .never
            showsVerticalScrollIndicator = false
            showsHorizontalScrollIndicator = false
            backgroundColor = .clear
            isAccessibilityElement = false
            accessibilityElementsHidden = true
            // Touches go to the page over it.
            panGestureRecognizer.isEnabled = false
        }
        required init?(coder: NSCoder) { nil }

        /// Only the screen in front takes it: under a sheet, or beneath a
        /// push, a second taker would leave the system with two and none.
        override var scrollsToTop: Bool {
            get { inFront }
            set {}
        }

        private var controller: UIViewController? {
            var next: UIResponder? = self.next
            while let responder = next {
                if let controller = responder as? UIViewController { return controller }
                next = responder.next
            }
            return nil
        }

        private var inFront: Bool {
            guard let window, let controller else { return false }
            var front = window.rootViewController
            while let over = front?.presentedViewController, !over.isBeingDismissed { front = over }
            var mine: UIViewController? = controller
            while let at = mine {
                if at === front { return true }
                mine = at.parent
            }
            return false
        }

        override func layoutSubviews() {
            super.layoutSubviews()
            let size = CGSize(width: bounds.width, height: bounds.height + 1)
            if contentSize != size { contentSize = size }
            if contentOffset.y != 1 { contentOffset.y = 1 }
        }

        override func didMoveToWindow() {
            super.didMoveToWindow()
            guard window != nil else { return leaveBar() }
            // The bar is there once the screen is in its stack.
            DispatchQueue.main.async { [weak self] in self?.joinBar() }
        }

        private func joinBar() {
            guard window != nil, let found = controller?.navigationController?.navigationBar, found !== bar else { return }
            leaveBar()
            bar = found
            found.addGestureRecognizer(twice)
        }

        func leaveBar() {
            bar?.removeGestureRecognizer(twice)
            bar = nil
        }

        func scrollViewShouldScrollToTop(_ scrollView: UIScrollView) -> Bool {
            screen?.scrollToTop()
            return false
        }

        @objc private func tapped() {
            if window != nil, inFront { screen?.scrollToTop() }
        }

        /// Not on a button of the bar: two quick taps on one are two presses.
        func gestureRecognizer(_ recognizer: UIGestureRecognizer, shouldReceive touch: UITouch) -> Bool {
            guard recognizer === twice else { return true }
            let title = bar?.topItem?.titleView
            var view = touch.view
            while let at = view, !(at is UINavigationBar) {
                // The bar holds its title in a control of its own.
                if at === title { return true }
                if at is UIControl { return false }
                view = at.superview
            }
            return true
        }

        func gestureRecognizer(_ recognizer: UIGestureRecognizer,
                               shouldRecognizeSimultaneouslyWith other: UIGestureRecognizer) -> Bool {
            recognizer === twice
        }
    }
}
#endif
