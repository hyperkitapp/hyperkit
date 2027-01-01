import SwiftUI
import WebKit

/// A walk through the app, written on its launch line: open a page, press
/// something, wait, take a picture, say what the bar holds. For a script or
/// an agent that has no hands and may not record the screen.
///
///     MyApp -walk "open:/threads; wait:4; tap:New thread; shot:/tmp/new.png; report"
///
/// Debug builds only (`View.shellWalk`): in a release the argument is never
/// read. skills/hyperkit-verify has the steps and how to run one.
enum ShellWalk {
    enum Step: Equatable {
        /// Load a path of the app's own origin in the main screen.
        case open(String)
        /// Present a path as a sheet.
        case sheet(String)
        /// Press the first visible link or button in the top page with this
        /// text, or this `#id`.
        case tap(String)
        /// Press an item of the bar, by its `data-shell-item`.
        case item(String)
        /// Open a tab, by its `data-shell-tab`.
        case tab(String)
        /// Pull in the list to the left (a phone) and press its link to this
        /// path; says how long the page took to take the screen.
        case pick(String)
        case back
        case wait(Double)
        /// Size the window (a Mac).
        case size(Double, Double)
        /// `dark` or `light`.
        case appearance(dark: Bool)
        /// Write a picture of the window, as a PNG.
        case shot(String)
        /// Print the top screen's title, and each window's toolbar.
        case report
    }

    /// The steps of a script, in order. A step it does not know is said and
    /// passed over.
    static func steps(_ script: String, unknown: (String) -> Void = { _ in }) -> [Step] {
        script.split(separator: ";").compactMap { part in
            let text = part.trimmingCharacters(in: .whitespacesAndNewlines)
            guard !text.isEmpty else { return nil }
            let halves = text.split(separator: ":", maxSplits: 1).map { $0.trimmingCharacters(in: .whitespaces) }
            let value = halves.count > 1 ? halves[1] : ""
            switch (halves[0], value.isEmpty) {
            case ("open", false): return .open(value)
            case ("sheet", false): return .sheet(value)
            case ("tap", false): return .tap(value)
            case ("item", false): return .item(value)
            case ("tab", false): return .tab(value)
            case ("pick", false): return .pick(value)
            case ("shot", false): return .shot(value)
            case ("back", true): return .back
            case ("report", true): return .report
            case ("appearance", false) where ["dark", "light"].contains(value): return .appearance(dark: value == "dark")
            case ("wait", false): if let seconds = Double(value), seconds >= 0 { return .wait(seconds) }
            case ("size", false):
                let sides = value.split(separator: "x").compactMap { Double($0) }
                if sides.count == 2, sides.allSatisfy({ $0 > 0 }) { return .size(sides[0], sides[1]) }
            default: break
            }
            unknown(text)
            return nil
        }
    }

    /// A page a script names: a path of the origin, never another site.
    static func page(_ path: String, on origin: URL) -> URL? {
        guard let url = URL(string: path, relativeTo: origin)?.absoluteURL, url.isSameOrigin(as: origin) else { return nil }
        return url
    }
}

public extension View {
    /// Runs the walk on the app's launch line (`-walk "…"`), once, in a
    /// debug build. Nothing in a release build.
    @ViewBuilder
    func shellWalk(_ model: ShellStackModel?) -> some View {
        #if DEBUG
        task(id: model.map { ObjectIdentifier($0) }) { if let model { await ShellWalker.run(model) } }
        #else
        self
        #endif
    }
}

#if DEBUG
@MainActor
enum ShellWalker {
    private static var walked = false

    static func run(_ model: ShellStackModel, script: String? = UserDefaults.standard.string(forKey: "walk")) async {
        guard !walked, let script else { return }
        walked = true
        for step in ShellWalk.steps(script, unknown: { say("not a step: \($0)") }) {
            guard !Task.isCancelled else { return say("stopped: the app put another stack in this one's place") }
            await take(step, model)
        }
        say("done")
    }

    /// One line on stderr, which is not buffered: a walk cut short still
    /// leaves what it said.
    static func say(_ line: String) {
        FileHandle.standardError.write(Data("WALK \(line)\n".utf8))
    }

    private static func take(_ step: ShellWalk.Step, _ model: ShellStackModel) async {
        switch step {
        case .open(let path):
            guard let url = ShellWalk.page(path, on: model.origin) else { return say("not a page of this origin: \(path)") }
            model.root.load(url)
            await arrive(model)
        case .sheet(let path):
            guard let url = ShellWalk.page(path, on: model.origin) else { return say("not a page of this origin: \(path)") }
            model.present(url, as: .sheet)
            await arrive(model)
        case .tap(let label):
            // The page may still be coming: looked for, for a while.
            for _ in 0..<120 where !Task.isCancelled {
                draw(model.top.webView)
                // A picture being looked at is over the page: its viewer's
                // own buttons come first.
                if looked(label) { return say("tapped \(label) in the viewer") }
                if await press(label, in: model.top.webView) { return say("tapped \(label)") }
                try? await Task.sleep(for: .milliseconds(250))
            }
            say("nothing to tap: \(label)")
        case .item(let id): model.top.activate(item: id)
        case .tab(let id):
            // The page that declares the tabs may still be coming.
            guard await become({ model.lineageTabs.contains { $0.id == id } }) else { return say("no such tab: \(id)") }
            model.activateTab(id)
            await arrive(model)
        case .pick(let path):
            let lane = model.visible.id
            model.openDrawer(lane)
            guard model.drawerLaneID == lane, let list = model.visible.drawer else { return say("no list to the left") }
            guard await become({ list.settled }) else { return say("the list never settled") }
            try? await Task.sleep(for: .seconds(1))
            let was = model.visible.root, began = ContinuousClock.now
            guard await press(path, in: list.webView) else { return say("not in the list: \(path)") }
            for _ in 0..<1_000 where model.visible.root === was { try? await Task.sleep(for: .milliseconds(5)) }
            say("picked \(path) in \(Int((ContinuousClock.now - began) / .milliseconds(1))) ms")
        case .back: _ = model.dismissTop()
        case .wait(let seconds): try? await Task.sleep(for: .seconds(seconds))
        case .size(let width, let height): size(width, height)
        case .appearance(let dark): appearance(dark: dark)
        case .shot(let path): say(await shot(to: path) ? "shot \(path)" : "no picture: \(path)")
        case .report: report(model)
        }
    }

    /// Waits for what a step opened to be on screen, so a slow machine takes
    /// longer and does not take another picture. Says so when it never is.
    private static func arrive(_ model: ShellStackModel) async {
        let there = await become {
            draw(model.top.webView)
            // Settled before its load has begun is the page it leaves.
            return model.top.committedSinceLoad && model.top.settled
        }
        guard there else { return say("still loading: \(model.top.requestedURL?.path ?? "-")\(model.top.loadFailure == nil ? "" : " (failed)")") }
        await model.top.drawn(within: ShellStackModel.arrivalLimit)
    }

    private static func become(_ ready: () -> Bool) async -> Bool {
        for _ in 0..<300 {
            if ready() { return true }
            guard !Task.isCancelled else { return false }
            try? await Task.sleep(for: .milliseconds(100))
        }
        return false
    }

    /// Keeps a page drawing with its window behind others: WebKit stops a
    /// covered page's transitions, and a picture catches it half faded. A
    /// name WebKit has not published, so only in a debug build.
    private static func draw(_ view: WKWebView) {
        #if os(macOS)
        let name = Selector(("_setWindowOcclusionDetectionEnabled:"))
        guard view.responds(to: name), let method = view.method(for: name) else { return }
        typealias Set = @convention(c) (AnyObject, Selector, ObjCBool) -> Void
        unsafeBitCast(method, to: Set.self)(view, name, false)
        #endif
    }

    /// Presses what the picture viewer offers for the picture in view, by
    /// its words, when one is open (an iPhone or iPad).
    private static func looked(_ label: String) -> Bool {
        #if os(iOS)
        var top = window?.rootViewController
        while let over = top?.presentedViewController { top = over }
        return (top as? ShellPictureViewer)?.act(named: label) ?? false
        #else
        return false
        #endif
    }

    private static func press(_ label: String, in view: WKWebView) async -> Bool {
        guard let data = try? JSONEncoder().encode(label), let text = String(data: data, encoding: .utf8) else { return false }
        let script = """
        (function(want) {
          var all = Array.prototype.slice.call(document.querySelectorAll("a, button, [role=button], summary, img[id]"));
          var seen = all.filter(function(e) { return e.getClientRects().length > 0; });
          var hit = seen.find(function(e) {
            return "#" + e.id === want || e.textContent.trim() === want || e.getAttribute("href") === want || e.getAttribute("aria-label") === want;
          });
          if (hit) { hit.click(); }
          return !!hit;
        })(\(text))
        """
        return (try? await view.evaluateJavaScript(script)) as? Bool ?? false
    }

    #if os(macOS)
    private static var window: NSWindow? {
        let shown = NSApp.windows.filter { $0.isVisible && $0.contentView != nil }
        return shown.first(where: \.isSheet) ?? NSApp.keyWindow ?? shown.first
    }

    private static func size(_ width: Double, _ height: Double) {
        guard let window = NSApp.windows.first(where: { $0.isVisible && !$0.isSheet }) else { return }
        window.setFrame(NSRect(x: 40, y: 40, width: width, height: height), display: true)
        // In front: WebKit slows a page in a window behind others, and a
        // picture of it catches it half drawn.
        NSApp.activate()
        window.orderFrontRegardless()
    }

    private static func appearance(dark: Bool) { NSApp.appearance = NSAppearance(named: dark ? .darkAqua : .aqua) }

    /// The window as the window server drew it (the bar's glass, the lit
    /// segment), which an app may ask for its own windows without leave to
    /// record the screen; then each page over its place, from WebKit, since
    /// a page draws in another process.
    private static func shot(to path: String) async -> Bool {
        guard let window, let frame = window.contentView?.superview ?? window.contentView else { return false }
        func pages(in view: NSView) -> [WKWebView] {
            view.subviews.flatMap { ($0 as? WKWebView).map { [$0] } ?? pages(in: $0) }
        }
        var drawn: [(WKWebView, NSImage)] = []
        // A tab out of view is there still, with nothing of it showing.
        func seen(_ view: NSView) -> Bool {
            sequence(first: view, next: \.superview).allSatisfy { !$0.isHidden && $0.alphaValue > 0 && ($0.layer?.opacity ?? 1) > 0 }
        }
        for page in pages(in: frame) where seen(page) {
            if let image = try? await page.takeSnapshot(configuration: nil) { drawn.append((page, image)) }
        }
        var picture: NSBitmapImageRep?
        // It left the SDK, so it is looked up as the app runs.
        typealias Capture = @convention(c) (CGRect, UInt32, UInt32, UInt32) -> Unmanaged<CGImage>?
        if let symbol = dlsym(UnsafeMutableRawPointer(bitPattern: -2), "CGWindowListCreateImage"),
           // This window alone (8); its bounds without the shadow (1), at full scale (8).
           let image = unsafeBitCast(symbol, to: Capture.self)(.null, 8, UInt32(window.windowNumber), 1 | 8)?.takeRetainedValue() {
            picture = NSBitmapImageRep(cgImage: image)
            picture?.size = window.frame.size
        } else if let rep = frame.bitmapImageRepForCachingDisplay(in: frame.bounds) {
            frame.cacheDisplay(in: frame.bounds, to: rep)
            picture = rep
        }
        guard let picture, let context = NSGraphicsContext(bitmapImageRep: picture) else { return false }
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = context
        // Below the bar's line: what is above it is the window's own.
        let below = window.contentLayoutRect
        NSBezierPath(rect: NSRect(x: below.minX, y: below.minY, width: below.width, height: below.height - 1)).addClip()
        for (page, image) in drawn { image.draw(in: page.convert(page.bounds, to: nil)) }
        NSGraphicsContext.restoreGraphicsState()
        return write(picture.representation(using: .png, properties: [:]), to: path)
    }

    private static func report(_ model: ShellStackModel) {
        say("top document=\(model.top.state?.title ?? "-") header=\(model.top.state?.header?.title ?? "-") url=\(model.top.state?.url ?? "-")")
        for window in NSApp.windows where window.isVisible {
            let items = (window.toolbar?.items ?? []).map(\.label).filter { !$0.isEmpty }
            say("window title=\(window.title) sheet=\(window.isSheet) items=\(items) frame=\(window.frame)")
        }
    }
    #else
    private static var window: UIWindow? {
        UIApplication.shared.connectedScenes.compactMap { ($0 as? UIWindowScene)?.keyWindow }.first
    }

    private static func size(_ width: Double, _ height: Double) { say("a device's window keeps its size") }
    private static func appearance(dark: Bool) { window?.overrideUserInterfaceStyle = dark ? .dark : .light }

    private static func shot(to path: String) async -> Bool {
        guard let window else { return false }
        let picture = UIGraphicsImageRenderer(bounds: window.bounds).image { _ in
            window.drawHierarchy(in: window.bounds, afterScreenUpdates: true)
        }
        return write(picture.pngData(), to: path)
    }

    private static func report(_ model: ShellStackModel) {
        say("top document=\(model.top.state?.title ?? "-") header=\(model.top.state?.header?.title ?? "-") url=\(model.top.state?.url ?? "-")")
        say("depth=\(model.visible.path.count) bar=\(model.tabBarShown) sheet=\(model.sheet != nil) wide=\(model.wideLayout)")
    }
    #endif

    private static func write(_ data: Data?, to path: String) -> Bool {
        guard let data else { return false }
        return (try? data.write(to: URL(fileURLWithPath: path))) != nil
    }
}
#endif
