import SwiftUI
import WebKit
import UniformTypeIdentifiers
#if os(iOS)
import QuickLook
#else
import Quartz
#endif

/// Pictures and files to look at (`ShellLook`): a picture the page shows,
/// tapped, with every other of its pictures in the row, or a link to a file
/// the system can show (a picture, a PDF). They are fetched with the page's
/// own session into a folder of their own and shown by the system's own viewers:
/// on an iPhone or iPad pictures in `ShellPictureViewer`, anything else in
/// Quick Look, which moves between them, makes one larger, shares one and
/// (on a Mac) opens one in the app that owns it. Nothing of that is drawn or
/// imitated by the page.
///
/// One look at a time: from the tap until its viewer is closed, it is
/// `current`, and a tap meanwhile opens nothing more. The folder goes when
/// it is closed.
@MainActor
final class ShellPreview: NSObject {
    /// Where a look is. `opening`: tapped, its viewer not up yet (a file
    /// that is not a picture is on its way, or the picture's place in the
    /// page is being read). `open`: its viewer is up. `closed`: done, by
    /// whichever way it ended.
    enum Phase { case opening, open, closed }

    /// The one look under way, opening or open. Every way a look ends goes
    /// through `close()`, which clears it: the viewer closed, the file
    /// pressed not coming, the page moving on while it opens, the screen it
    /// was opened from leaving the window. A phone on a slow link opened
    /// a viewer for every tap made while a file came (0.36.2 and earlier).
    private(set) static var current: ShellPreview?

    /// No more than this many files are fetched for one look: those nearest
    /// the one pressed.
    static let most = 40

    private(set) var phase: Phase = .opening
    private let folder: URL
    private var files: [URL] = []
    /// Where each fetched file's picture stands in the page.
    private var frames: [URL: CGRect] = [:]
    private weak var page: WKWebView?
    /// The page has moved on since the tap: its places are not the files'.
    private var pageMoved = false
    private var work: Task<Void, Never>?
    private var watcher: Watcher?
    /// The file pressed.
    private var pressed: URL?
    #if os(iOS)
    private var viewer: ShellPictureViewer?
    #else
    private var chain: Responder?
    private var closing: NSObjectProtocol?
    /// What the panel shows: the page's picture, then the file.
    private var items: [Item] = []
    /// The look this one takes the panel from, once it is up.
    private var replacing: ShellPreview?
    /// While the panel is kept clear until Quick Look has placed it
    /// (`hold`): what watches its frame, and what shows it.
    private var placing: [NSObjectProtocol] = []
    private var showing: Task<Void, Never>?
    private weak var cleared: NSView?
    #endif

    /// What can be done with each picture of the row, by its address.
    private var actions: [URL: [Action]] = [:]

    private init(folder: URL, page: WKWebView) {
        self.folder = folder
        self.page = page
    }

    /// What the page already has of the file pressed: a picture's loaded
    /// bytes (read back from WebKit's cache) and where they came from.
    struct Shown {
        var bytes: Data?
        var type: String?
        var url: URL?
        /// A picture the page shows (an `<img>`), rather than a link.
        var picture = true
        var localName: String?
        var localSize: Int64?
        /// How many pixels wide the file is, as the page's `srcset` says.
        var width: Double?
    }

    /// Something to do with a picture while it is looked at: a link or a
    /// button of its page (`data-shell-actions` names it by its id), with
    /// its words and its sign. A press closes the viewer and clicks it.
    struct Action: Equatable {
        var id: String
        var label: String
        var icon: String?
    }

    /// The script that clicks the page's element an action stands for.
    static func click(_ action: Action) -> String {
        let id = (try? JSONSerialization.data(withJSONObject: [action.id])).flatMap { String(data: $0, encoding: .utf8) } ?? "[]"
        return "(function(){var e=document.getElementById(\(id)[0]);if(e){e.click();}})()"
    }

    /// What the screen says to a challenge from its own origin
    /// (`ShellScreen.answer`): the same certificate the page is trusted with.
    typealias Answer = @MainActor (URLAuthenticationChallenge) async -> (URLSession.AuthChallengeDisposition, URLCredential?)

    /// Show `urls` (already known to be the app's own), opened at `index`,
    /// each standing at its place in `frames`. Says whether a look began: none does while
    /// another is opening or open (on a Mac, whose one panel stands beside
    /// the page, a click on another file shows that one in it instead).
    ///
    /// The viewer opens at once, with the picture the page has (`shown`: its
    /// own bytes, else a snapshot of its place), and the file takes its
    /// place when it is in; when those bytes are the file, nothing more is
    /// fetched. On an iPhone or
    /// iPad that is `ShellPictureViewer`, whose corner fills as the file
    /// comes; one that is not a picture then goes to Quick Look. On a Mac
    /// it is Quick Look's panel, whose title says how much is in. Nothing
    /// is drawn over the page, and closing the viewer stops the file.
    ///
    /// Each is fetched by the page's own web view (`WKDownload`), so it goes
    /// as the page's requests do: with its cookies, its server's certificate
    /// answered by `answer` as the page's is (a server known by its pinned
    /// key, `ShellConfiguration.trustServer`), and under the app's allowance
    /// for web content. A URLSession of its own had none of that: a server
    /// with its own certificate, reached anywhere but the local network,
    /// refused every file and nothing opened (0.34.0).
    @discardableResult
    static func show(_ urls: [URL], at index: Int, frames: [URL: CGRect] = [:], shown: Shown = Shown(),
                     actions: [URL: [Action]] = [:], from webView: WKWebView, answer: Answer? = nil) -> Bool {
        guard urls.indices.contains(index) else { return false }
        #if os(macOS)
        var previous: ShellPreview?
        #endif
        #if os(macOS)
        // A panel no longer up ended its look, however it went.
        if let current, current.phase == .open, current.panel?.isVisible != true { current.close() }
        #endif
        if let current {
            #if os(macOS)
            // The panel stands beside the page: a click on another file
            // while it is open shows that one in it instead. A click on the
            // one it shows brings it forward; one while it opens does nothing.
            guard current.phase == .open else { return false }
            guard current.pressed != urls[index] else {
                current.panel?.orderFront(nil)
                return false
            }
            current.work?.cancel()
            previous = current
            #else
            return false
            #endif
        }
        sweep()
        let folder = FileManager.default.temporaryDirectory
            .appendingPathComponent(folderPrefix + UUID().uuidString, isDirectory: true)
        let preview = ShellPreview(folder: folder, page: webView)
        preview.pressed = urls[index]
        preview.actions = actions
        #if os(macOS)
        preview.replacing = previous
        #endif
        current = preview
        preview.watch(webView)
        let (wanted, pressed) = nearest(urls, to: index)
        preview.work = Task { @MainActor in
            await preview.openAtOnce(wanted, at: pressed, frames: frames, shown: shown,
                                     from: webView, answer: answer)
        }
        return true
    }

    static let folderPrefix = "preview-"
    private static var swept = false

    /// Folders of looks a process before this one left behind (it ended
    /// with a viewer open): the first look of a run takes them away.
    static func sweep() {
        guard !swept else { return }
        swept = true
        let temporary = FileManager.default.temporaryDirectory
        let names = (try? FileManager.default.contentsOfDirectory(atPath: temporary.path)) ?? []
        for name in names where name.hasPrefix(folderPrefix) {
            try? FileManager.default.removeItem(at: temporary.appendingPathComponent(name))
        }
    }

    /// For tests: the next look sweeps again.
    static func sweepAgain() { swept = false }

    /// The page `webView` shows has moved on (a new document, or a live
    /// navigation): a look from it still opening is let go, and an open one
    /// no longer goes back into the page's places, which are not its files'.
    static func pageMoved(_ webView: WKWebView) {
        guard let current, current.page === webView else { return }
        if current.phase == .opening { return current.close() }
        current.pageMoved = true
    }

    /// The part of the page's picture in sight, as it is drawn in `frame`
    /// of `webView`, and where that part stands. WebKit draws only what is
    /// in sight: a picture half off the screen is the half the person saw.
    static func snapshot(of frame: CGRect?, in webView: WKWebView) async -> (PlatformImage, CGRect)? {
        guard let frame, webView.window != nil else { return nil }
        let inSight = frame.intersection(webView.bounds)
        guard !inSight.isNull, inSight.width >= 1, inSight.height >= 1 else { return nil }
        let configuration = WKSnapshotConfiguration()
        configuration.rect = inSight
        guard let image = try? await webView.takeSnapshot(configuration: configuration) else { return nil }
        return (image, inSight)
    }

    #if os(iOS)
    typealias PlatformImage = UIImage
    #else
    typealias PlatformImage = NSImage
    #endif

    /// How long a link's file has to come before its viewer opens without it.
    static var linkWait: Duration = .milliseconds(300)

    /// What a download came to, once it has. Those waiting on it (`within`)
    /// are woken when it comes, not by looking again and again.
    @MainActor
    final class Arrival {
        private(set) var done = false
        private(set) var file: URL?
        private var waiting: [CheckedContinuation<Void, Never>] = []

        /// It came: `file`, or nil for a download that failed.
        func arrive(_ file: URL?) {
            self.file = file
            done = true
            wake()
        }

        /// Until it comes or `wake` is called, whichever is first.
        fileprivate func wait() async {
            guard !done else { return }
            await withCheckedContinuation { waiting.append($0) }
        }

        fileprivate func wake() {
            let woken = waiting
            waiting = []
            for one in woken { one.resume() }
        }
    }

    /// Whether `arrival` is in within `wait`: woken by its coming, by the
    /// deadline, or by the task being cancelled, whichever is first. The
    /// sleep is the deadline itself.
    static func within(_ wait: Duration, _ arrival: Arrival) async -> Bool {
        guard !arrival.done, !Task.isCancelled else { return arrival.done }
        let deadline = Task { @MainActor in
            try? await Task.sleep(for: wait)
            arrival.wake()
        }
        await withTaskCancellationHandler {
            await arrival.wait()
        } onCancel: {
            Task { @MainActor in arrival.wake() }
        }
        deadline.cancel()
        return arrival.done
    }

    /// The page's bytes, when they are the pressed file itself (no larger
    /// one to fetch), written as that file.
    private func fileFromPage(_ shown: Shown, for url: URL, at pressed: Int) -> URL? {
        guard let bytes = shown.bytes, shown.url == url else { return nil }
        let place = folder.appendingPathComponent(String(pressed), isDirectory: true)
        let file = place.appendingPathComponent(ShellScreen.fileName(url.lastPathComponent, type: shown.type))
        do {
            try FileManager.default.createDirectory(at: place, withIntermediateDirectories: true)
            try bytes.write(to: file)
            return file
        } catch { return nil }
    }

    /// Follow the web view out of the window: a look still opening from a
    /// screen that has gone is let go.
    private func watch(_ webView: WKWebView) {
        let watcher = Watcher()
        watcher.gone = { [weak self] in
            guard let self, self.phase == .opening else { return }
            self.close()
        }
        webView.addSubview(watcher)
        self.watcher = watcher
    }

    #if os(iOS)
    typealias PlatformView = UIView
    #else
    typealias PlatformView = NSView
    #endif

    /// An empty view in the page's web view that hears it leave the window.
    /// Hosts trade a web view (out of one, into another, in one turn of the
    /// main loop), so it is gone only if it is still out on the next turn.
    final class Watcher: PlatformView {
        var gone: (() -> Void)?

        init() {
            super.init(frame: .zero)
            isHidden = true
            #if os(iOS)
            isUserInteractionEnabled = false
            #endif
        }
        required init?(coder: NSCoder) { fatalError("not from a coder") }

        #if os(iOS)
        override func didMoveToWindow() {
            super.didMoveToWindow()
            left()
        }
        #else
        override func viewDidMoveToWindow() {
            super.viewDidMoveToWindow()
            left()
        }
        override func hitTest(_ point: NSPoint) -> NSView? { nil }
        #endif

        private func left() {
            guard window == nil, superview != nil else { return }
            DispatchQueue.main.async { [weak self] in
                guard let self, self.window == nil else { return }
                self.gone?()
            }
        }
    }

    /// How long the files beside the pressed one have, once it is in.
    static var othersWait: Duration = .milliseconds(500)

    /// The stretch of `urls` around `index`, no longer than `most`, and where
    /// `index` stands in it.
    static func nearest(_ urls: [URL], to index: Int) -> ([URL], Int) {
        guard urls.count > most else { return (urls, index) }
        let from = min(max(index - most / 2, 0), urls.count - most)
        return (Array(urls[from..<from + most]), index - from)
    }

    /// Every file at once, each into a folder of its own (two may share a
    /// name: `folders` names them, by default by where each stood), by where
    /// it stood in `urls`. With `within`, those not in by then are stopped
    /// and left out.
    static func fetch(_ urls: [URL], from webView: WKWebView, into folder: URL, folders: [Int]? = nil,
                      answer: Answer?, within: Duration? = nil) async -> [Int: URL] {
        // The sleep is the deadline itself: how long the others are given.
        await fetch(urls, from: webView, into: folder, folders: folders, answer: answer,
                    until: within.map { within in { try? await Task.sleep(for: within) } })
    }

    /// As `fetch(_:from:into:folders:answer:within:)`, with the deadline
    /// any wait (`until`, its end stops those not in), and `each` told of
    /// each one as it comes, by its folder.
    static func fetch(_ urls: [URL], from webView: WKWebView, into folder: URL, folders: [Int]? = nil,
                      answer: Answer?, until deadline: (@MainActor () async -> Void)?,
                      each: (@MainActor (Int, URL?) -> Void)? = nil) async -> [Int: URL] {
        let names = folders ?? Array(urls.indices)
        let all = Task { @MainActor in
            await withTaskGroup(of: (Int, URL?).self) { group in
                for (index, url) in urls.enumerated() {
                    let own = folder.appendingPathComponent(String(names[index]), isDirectory: true)
                    group.addTask { @MainActor in
                        (names[index], await Fetch.file(url, by: webView, into: own, answer: answer))
                    }
                }
                var found: [Int: URL] = [:]
                for await (index, file) in group {
                    if let file { found[index] = file }
                    each?(index, file)
                }
                return found
            }
        }
        if let deadline {
            let stopping = Task { @MainActor in
                await deadline()
                all.cancel()
            }
            // Done before it: the deadline has nothing left to stop.
            Task { @MainActor in
                _ = await all.value
                stopping.cancel()
            }
        }
        // A look closed while they come stops them.
        return await withTaskCancellationHandler { await all.value } onCancel: { all.cancel() }
    }

    /// One file, downloaded by the page's web view. Only a 200 is kept: a
    /// page the server sends instead (its door, an error) is not a file.
    @MainActor
    final class Fetch: NSObject, WKDownloadDelegate {
        private let folder: URL
        private let answer: Answer?
        private let progress: ((Double?) -> Void)?
        private var file: URL?
        private var done: CheckedContinuation<URL?, Never>?
        private var download: WKDownload?
        private var watching: NSKeyValueObservation?
        private var stopped = false
        private var localName: String?
        private var expected: Int64 = 0

        private init(folder: URL, answer: Answer?, progress: ((Double?) -> Void)?) {
            self.folder = folder
            self.answer = answer
            self.progress = progress
        }

        /// The file, or nil. `progress` hears how much of it is in, 0 to 1,
        /// or nil while its size is not known. A task cancelled stops it.
        static func file(_ url: URL, by webView: WKWebView, into folder: URL, answer: Answer?,
                         localName: String? = nil, localSize: Int64? = nil,
                         progress: ((Double?) -> Void)? = nil) async -> URL? {
            let fetch = Fetch(folder: folder, answer: answer, progress: progress)
            fetch.localName = localName
            fetch.expected = localSize ?? 0
            return await withTaskCancellationHandler {
                await withCheckedContinuation { done in
                    fetch.done = done
                    if Task.isCancelled { return fetch.finish(nil) }
                    webView.startDownload(using: URLRequest(url: url)) { download in
                        download.delegate = fetch
                        fetch.started(download)
                    }
                }
            } onCancel: {
                Task { @MainActor in fetch.stop() }
            }
        }

        private func started(_ download: WKDownload) {
            self.download = download
            if stopped { return download.cancel(nil) }
            guard progress != nil else { return }
            // fractionCompleted can stay at zero for an unknown total. Observe
            // the bytes themselves and use the response length in that case.
            watching = download.progress.observe(\.completedUnitCount, options: [.initial, .new]) { [weak self] _, _ in
                Task { @MainActor in self?.report() }
            }
        }

        static func fraction(completed: Int64, total: Int64, expected: Int64) -> Double? {
            let size = total > 0 ? total : expected
            guard size > 0 else { return nil }
            return min(1, Double(max(0, completed)) / Double(size))
        }

        private func report() {
            guard done != nil, let seen = download?.progress else { return }
            progress?(Self.fraction(completed: seen.completedUnitCount, total: seen.totalUnitCount, expected: expected))
        }

        private func stop() {
            stopped = true
            download?.cancel(nil)
            finish(nil)
        }

        func download(_ download: WKDownload, decideDestinationUsing response: URLResponse,
                      suggestedFilename: String) async -> URL? {
            // Stopped (its look closed, its folder gone): nothing is made
            // again for it. A cancel that crossed this left a folder behind.
            if stopped { return nil }
            if let http = response as? HTTPURLResponse, http.statusCode != 200 {
                finish(nil)
                return nil
            }
            do { try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true) }
            catch { finish(nil); return nil }
            if response.expectedContentLength > 0 { expected = response.expectedContentLength }
            report()
            let file = folder.appendingPathComponent(ShellScreen.fileName(localName ?? suggestedFilename, type: response.mimeType))
            self.file = file
            return file
        }

        func download(_ download: WKDownload, respondTo challenge: URLAuthenticationChallenge)
            async -> (URLSession.AuthChallengeDisposition, URLCredential?) {
            await answer?(challenge) ?? (.performDefaultHandling, nil)
        }

        func downloadDidFinish(_ download: WKDownload) { finish(file) }

        func download(_ download: WKDownload, didFailWithError error: Error, resumeData: Data?) { finish(nil) }

        private func finish(_ file: URL?) {
            watching = nil
            guard let done else { return }
            self.done = nil
            done.resume(returning: file)
        }
    }

    /// The end of a look, whichever way it ended: what is on its way is
    /// stopped, its folder goes and another look can begin.
    func close() {
        guard phase != .closed else { return }
        phase = .closed
        work?.cancel()
        work = nil
        watcher?.removeFromSuperview()
        watcher = nil
        #if os(iOS)
        viewer = nil
        #else
        // Let go before it took the panel: the panel goes with the old one.
        if let replacing {
            self.replacing = nil
            replacing.close()
            QLPreviewPanel.shared()?.close()
        }
        if let closing { NotificationCenter.default.removeObserver(closing) }
        closing = nil
        if cleared != nil || !placing.isEmpty, let panel = QLPreviewPanel.shared() { placed(panel) }
        if let chain, let window = chain.window, window.nextResponder === chain {
            window.nextResponder = chain.nextResponder
        }
        chain = nil
        if let panel = QLPreviewPanel.shared(), panel.dataSource === self {
            panel.dataSource = nil
            panel.delegate = nil
        }
        #endif
        try? FileManager.default.removeItem(at: folder)
        if Self.current === self { Self.current = nil }
    }
}

#if os(iOS)
extension ShellPreview: QLPreviewControllerDataSource, @preconcurrency QLPreviewControllerDelegate {
    /// The viewer opens at once with the picture the page has (or none, for
    /// a link to a file), and the file comes in behind it. The neighbours
    /// follow as they always have, and join the row once in. A file that is
    /// not a picture (a PDF) goes to Quick Look, in the viewer's place, once in.
    ///
    /// The page's picture is its own loaded bytes, whole, as the page read
    /// them back from WebKit's cache. Without them (they did not come at
    /// once) it is a snapshot of its place in the web view, the part of it
    /// in sight, as the page drew it.
    fileprivate func openAtOnce(_ wanted: [URL], at pressed: Int, frames: [URL: CGRect], shown: Shown,
                                 from webView: WKWebView, answer: Answer?) async {
        let url = wanted[pressed]
        var frame = frames[url]
        var drawn = shown.bytes.flatMap(UIImage.init(data:))
        if drawn == nil, shown.picture, let seen = await Self.snapshot(of: frame, in: webView) {
            // It grows out of the part the person saw, and goes back there.
            drawn = seen.0
            frame = seen.1
        }
        guard phase == .opening, !Task.isCancelled else { return }
        let picture = ShellPictureViewer.Picture(drawn: drawn, frame: frame, actions: actions[url] ?? [])

        // A link to a file has no picture to open on: a file that comes at
        // once opens in its own viewer (Quick Look for a PDF), with no
        // black one before it; one that does not, in the viewer, its ring
        // filling.
        var download: Task<URL?, Never>?
        if drawn == nil, !shown.picture {
            let into = folder.appendingPathComponent(String(pressed), isDirectory: true)
            let arrival = Arrival()
            let file = Task { @MainActor [weak self] () -> URL? in
                let file = await Fetch.file(url, by: webView, into: into, answer: answer, progress: { [weak self] in
                    guard let viewer = self?.viewer else { return }
                    viewer.progress($0, of: picture)
                })
                arrival.arrive(file)
                return file
            }
            download = file
            let quick = await withTaskCancellationHandler {
                await Self.within(Self.linkWait, arrival)
            } onCancel: { file.cancel() }
            guard phase == .opening, !Task.isCancelled else { return file.cancel() }
            // (One that failed at once opens the viewer, which says so.)
            if quick, let first = arrival.file {
                files = [first]
                return present(at: 0, from: webView)
            }
        }

        let viewer = ShellPictureViewer(pictures: [picture], at: 0) { [weak self] in self?.place(of: $0.frame) }
        viewer.onClose = { [weak self] in self?.close() }
        viewer.onAction = { [weak webView] in webView?.evaluateJavaScript(Self.click($0)) }
        guard let top = Self.top(of: webView) else { return close() }
        self.viewer = viewer
        phase = .open
        watcher?.removeFromSuperview()
        watcher = nil
        top.present(viewer, animated: false)
        // UIKit can refuse (something else on its way in or out): then
        // there is no viewer to close, and the look ends here.
        guard top.presentedViewController === viewer else { return close() }

        let first: URL?
        if drawn != nil, let page = fileFromPage(shown, for: url, at: pressed) {
            first = page
        } else if let download {
            first = await withTaskCancellationHandler { await download.value } onCancel: { download.cancel() }
        } else {
            first = await Fetch.file(
                url, by: webView, into: folder.appendingPathComponent(String(pressed), isDirectory: true),
                answer: answer, progress: { [weak viewer] in viewer?.progress($0, of: picture) })
        }
        guard phase == .open, !Task.isCancelled else { return }
        guard let first else { return viewer.failed(picture) }
        guard Self.isPicture(first) else {
            // Not a picture: it and the rest go to Quick Look in the
            // viewer's place.
            return await instead(of: viewer, first, wanted, at: pressed, frames: frames,
                                 from: webView, answer: answer)
        }
        viewer.arrived(first, for: picture)

        var others = Array(wanted.indices)
        others.remove(at: pressed)
        let fetched = await Self.fetch(others.map { wanted[$0] }, from: webView, into: folder,
                                       folders: others, answer: answer, within: Self.othersWait)
        guard phase == .open, !Task.isCancelled else { return }
        // Only pictures join a row of pictures.
        func row(_ range: Range<Int>) -> [ShellPictureViewer.Picture] {
            range.compactMap { index in
                guard let file = fetched[index], Self.isPicture(file) else { return nil }
                return ShellPictureViewer.Picture(file: file, frame: frames[wanted[index]],
                                                  actions: actions[wanted[index]] ?? [])
            }
        }
        viewer.add(before: row(0..<pressed), after: row(pressed + 1..<wanted.count))
    }

    /// The pressed file was not a picture: Quick Look shows it and the files
    /// beside it.
    private func instead(of viewer: ShellPictureViewer, _ first: URL, _ wanted: [URL], at pressed: Int,
                         frames: [URL: CGRect], from webView: WKWebView, answer: Answer?) async {
        var others = Array(wanted.indices)
        others.remove(at: pressed)
        var fetched = await Self.fetch(others.map { wanted[$0] }, from: webView, into: folder,
                                       folders: others, answer: answer, within: Self.othersWait)
        guard phase == .open, !Task.isCancelled else { return }
        fetched[pressed] = first
        files = wanted.indices.compactMap { fetched[$0] }
        for (index, url) in wanted.enumerated() {
            if let file = fetched[index], let frame = frames[url] { self.frames[file] = frame }
        }
        viewer.onClose = nil
        self.viewer = nil
        let at = files.firstIndex(of: first) ?? 0
        guard let presenting = viewer.presentingViewController else { return close() }
        presenting.dismiss(animated: false) { [weak self] in
            guard let self, self.phase == .open else { return }
            self.quickLook(at: at, from: presenting)
        }
    }

    private static func top(of webView: WKWebView) -> UIViewController? {
        guard var top = webView.window?.rootViewController else { return nil }
        while let over = top.presentedViewController { top = over }
        return top
    }

    private func present(at index: Int, from webView: WKWebView) {
        guard let top = Self.top(of: webView) else { return close() }
        phase = .open
        watcher?.removeFromSuperview()
        watcher = nil
        // Pictures get the viewer that pages, zooms and drags down the way
        // Photos does; anything else, Quick Look.
        if files.allSatisfy(Self.isPicture) {
            let pictures = files.map { ShellPictureViewer.Picture(file: $0, frame: frames[$0]) }
            let viewer = ShellPictureViewer(pictures: pictures, at: index) { [weak self] in
                self?.place(of: $0.frame)
            }
            viewer.onClose = { [weak self] in self?.close() }
            self.viewer = viewer
            top.present(viewer, animated: false)
            if top.presentedViewController !== viewer { close() }
            return
        }
        quickLook(at: index, from: top)
    }

    private func quickLook(at index: Int, from top: UIViewController) {
        let viewer = QLPreviewController()
        viewer.dataSource = self
        viewer.delegate = self
        viewer.currentPreviewItemIndex = index
        top.present(viewer, animated: true)
        if top.presentedViewController !== viewer { close() }
    }

    static func isPicture(_ file: URL) -> Bool {
        UTType(filenameExtension: file.pathExtension)?.conforms(to: .image) ?? false
    }

    /// Where a picture that stood at `frame` in the page stands, in the
    /// window, while it is in sight there and the page has not moved on.
    private func place(of frame: CGRect?) -> CGRect? {
        guard !pageMoved, let page, let frame, page.window != nil, page.bounds.intersects(frame) else { return nil }
        return page.convert(frame, to: nil)
    }

    func numberOfPreviewItems(in controller: QLPreviewController) -> Int { files.count }

    func previewController(_ controller: QLPreviewController, previewItemAt index: Int) -> QLPreviewItem {
        files[index] as NSURL
    }

    func previewControllerDidDismiss(_ controller: QLPreviewController) { close() }

    // The picture's own place in the page: with it the system opens the
    // viewer out of the picture, and a flick down sends it back there, as
    // Photos and Messages do.
    func previewController(
        _ controller: QLPreviewController, frameFor item: QLPreviewItem,
        inSourceView view: AutoreleasingUnsafeMutablePointer<UIView?>
    ) -> CGRect {
        guard !pageMoved, let page, let file = item.previewItemURL, let frame = frames[file],
              page.bounds.intersects(frame) else { return .zero }
        view.pointee = page
        return frame
    }
}
#else
extension ShellPreview: @preconcurrency QLPreviewPanelDataSource, QLPreviewPanelDelegate {
    /// One thing the panel shows: what the page drew (a picture of it, in a
    /// file of its own) until the file is in, then the file. Its title says
    /// how much is in meanwhile, in the panel's own bar.
    final class Item: NSObject, QLPreviewItem {
        var previewItemURL: URL?
        let name: String
        /// Whether what it shows is the page's picture, not the file.
        var standIn: Bool
        /// How much of the file is in, 0 to 1, or nil while its size is not known.
        var fraction: Double?
        var coming = true
        var failed = false

        init(url: URL?, name: String, standIn: Bool) {
            previewItemURL = url
            self.name = name
            self.standIn = standIn
        }

        var previewItemTitle: String? {
            if failed { return name + " \u{2014} " + (standIn ? "Full resolution didn\u{2019}t load" : "Didn\u{2019}t load") }
            guard coming else { return name }
            let what = standIn ? "Loading full resolution" : "Loading"
            return name + " \u{2014} " + what + (fraction.map { " \(Int($0 * 100))%" } ?? "")
        }
    }

    static func releaseBlob(_ url: URL, from webView: WKWebView) {
        guard url.scheme == "blob" else { return }
        webView.callAsyncJavaScript("URL.revokeObjectURL(address)", arguments: ["address": url.absoluteString],
                                    in: nil, in: .page, completionHandler: nil)
    }

    /// The panel opens at once, on the picture the page drew for the link
    /// (a snapshot, written to a file Quick Look can show), and the file
    /// takes its place when it is in. Nothing is drawn over the page.
    fileprivate func openAtOnce(_ wanted: [URL], at pressed: Int, frames: [URL: CGRect], shown: Shown,
                                from webView: WKWebView, answer: Answer?) async {
        let url = wanted[pressed]
        defer { Self.releaseBlob(url, from: webView) }
        let name = shown.localName ?? url.lastPathComponent
        // The page's bytes are the file: it is all there is.
        if let page = fileFromPage(shown, for: url, at: pressed) {
            let item = Item(url: page, name: name, standIn: false)
            item.coming = false
            items = [item]
            guard present(at: 0, from: webView) else { return }
            return await neighbours(of: item, wanted, at: pressed, from: webView, answer: answer)
        }
        // Quick Look sizes its panel to the picture it shows, by its pixels,
        // and does so again once that has loaded, over any frame set before.
        // The page's picture is a smaller copy, so it stands in at the
        // file's size: the panel takes the size it will keep for the file.
        let bounds = webView.window?.screen?.visibleFrame.size
        var standIn: URL?
        if let bytes = shown.bytes {
            standIn = writeStandIn(bytes, type: shown.type, width: shown.width, within: bounds)
        } else if shown.picture, let seen = await Self.snapshot(of: frames[url], in: webView),
                  let tiff = seen.0.tiffRepresentation {
            standIn = writeStandIn(tiff, type: "image/tiff", width: shown.width, within: bounds)
        }
        guard phase == .opening, !Task.isCancelled else { return }
        let item = Item(url: standIn, name: name, standIn: standIn != nil)
        items = [item]
        guard present(at: 0, from: webView) else { return }

        var told = -1
        let first = await Fetch.file(
            url, by: webView, into: folder.appendingPathComponent(String(pressed), isDirectory: true),
            answer: answer, localName: shown.localName, localSize: shown.localSize,
            progress: { [weak self, weak item] fraction in
                guard let self, let item, item.coming else { return }
                item.fraction = fraction
                // The bar says it in tens: what moves it is the file.
                let tens = fraction.map { Int($0 * 10) } ?? -1
                if tens != told { told = tens; self.refresh() }
            })
        guard phase == .open, !Task.isCancelled else { return }
        item.coming = false
        guard let first else {
            item.failed = true
            return refresh()
        }
        item.previewItemURL = first
        item.standIn = false
        reload(at: 0)
        await neighbours(of: item, wanted, at: pressed, from: webView, answer: answer)
    }

    /// The files beside the pressed one, if they come quickly, join it.
    private func neighbours(of item: Item, _ wanted: [URL], at pressed: Int, from webView: WKWebView,
                            answer: Answer?) async {
        var others = Array(wanted.indices)
        others.remove(at: pressed)
        let fetched = await Self.fetch(others.map { wanted[$0] }, from: webView, into: folder,
                                       folders: others, answer: answer, within: Self.othersWait)
        guard phase == .open, !Task.isCancelled else { return }
        func row(_ range: Range<Int>) -> [Item] {
            range.compactMap { index in
                guard let file = fetched[index] else { return nil }
                let item = Item(url: file, name: wanted[index].lastPathComponent, standIn: false)
                item.coming = false
                return item
            }
        }
        let before = row(0..<pressed)
        items = before + [item] + row(pressed + 1..<wanted.count)
        if items.count > 1 { reload(at: before.count) }
    }

    /// The pixel size the page's picture (`pixels`) stands in at, for a file
    /// `width` pixels wide, or nil to leave it as it is. Quick Look never
    /// shows a picture larger than the screen, so no larger than `bounds`
    /// either: past that, the panel is the same.
    static func standInSize(_ pixels: CGSize, width: Double?, within bounds: CGSize?) -> CGSize? {
        guard let width, pixels.width >= 1, pixels.height >= 1, width > pixels.width else { return nil }
        var size = CGSize(width: width, height: width * pixels.height / pixels.width)
        if let bounds, bounds.width >= 1, bounds.height >= 1 {
            let fit = min(1, bounds.width / size.width, bounds.height / size.height)
            size = CGSize(width: size.width * fit, height: size.height * fit)
        }
        size = CGSize(width: size.width.rounded(), height: size.height.rounded())
        return size.width > pixels.width ? size : nil
    }

    /// The page's picture, as a file of its own in the look's folder, at the
    /// size it stands in at (`standInSize`).
    private func writeStandIn(_ bytes: Data, type: String?, width: Double?, within bounds: CGSize?) -> URL? {
        guard let bitmap = NSBitmapImageRep(data: bytes) else {
            return type == "image/tiff" ? nil : writeStandIn(bytes, type: type)
        }
        let pixels = CGSize(width: bitmap.pixelsWide, height: bitmap.pixelsHigh)
        guard let size = Self.standInSize(pixels, width: width, within: bounds) else {
            if type != "image/tiff" { return writeStandIn(bytes, type: type) }
            return bitmap.representation(using: .png, properties: [:]).flatMap { writeStandIn($0, type: "image/png") }
        }
        guard let larger = NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: Int(size.width), pixelsHigh: Int(size.height),
            bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
            colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0),
            let context = NSGraphicsContext(bitmapImageRep: larger) else { return writeStandIn(bytes, type: type) }
        NSGraphicsContext.saveGraphicsState()
        NSGraphicsContext.current = context
        context.imageInterpolation = .high
        bitmap.draw(in: CGRect(origin: .zero, size: size), from: .zero, operation: .copy,
                    fraction: 1, respectFlipped: false, hints: nil)
        NSGraphicsContext.restoreGraphicsState()
        guard let png = larger.representation(using: .png, properties: [:]) else { return writeStandIn(bytes, type: type) }
        return writeStandIn(png, type: "image/png")
    }

    private func writeStandIn(_ bytes: Data, type: String?) -> URL? {
        let place = folder.appendingPathComponent("drawn", isDirectory: true)
        do {
            try FileManager.default.createDirectory(at: place, withIntermediateDirectories: true)
            let file = place.appendingPathComponent(ShellScreen.fileName("picture", type: type ?? "image/png"))
            try bytes.write(to: file)
            return file
        } catch { return nil }
    }

    fileprivate var panel: QLPreviewPanel? {
        guard let panel = QLPreviewPanel.shared(), panel.dataSource === self else { return nil }
        return panel
    }

    /// The item in view says again what it is.
    private func refresh() { panel?.refreshCurrentPreviewItem() }

    private func reload(at index: Int) {
        guard let panel else { return }
        panel.reloadData()
        panel.currentPreviewItemIndex = index
        panel.refreshCurrentPreviewItem()
    }

    static func isPicture(_ file: URL) -> Bool {
        UTType(filenameExtension: file.pathExtension)?.conforms(to: .image) ?? false
    }

    /// Stands in the window's chain of responders, after the window, which
    /// is where the panel looks for whoever says what it shows.
    final class Responder: NSResponder {
        weak var preview: ShellPreview?
        weak var window: NSWindow?

        override func acceptsPreviewPanelControl(_ panel: QLPreviewPanel!) -> Bool { preview != nil }

        override func beginPreviewPanelControl(_ panel: QLPreviewPanel!) {
            panel.dataSource = preview
            panel.delegate = preview
        }

        // The panel is kept showing what it shows when another window comes
        // to the front; the files go when the panel closes.
        override func endPreviewPanelControl(_ panel: QLPreviewPanel!) {}

        // Esc closes it from the page's window too (the page let the key
        // go), as it does from the panel.
        override func cancelOperation(_ sender: Any?) {
            guard let preview, preview.phase == .open, let panel = preview.panel, panel.isVisible else {
                return super.cancelOperation(sender)
            }
            panel.close()
        }
    }

    private func present(at index: Int, from webView: WKWebView) -> Bool {
        guard let panel = QLPreviewPanel.shared(), webView.window != nil else {
            close()
            return false
        }
        // The look it takes the panel from goes, its file with it.
        if let replacing {
            self.replacing = nil
            replacing.close()
        }
        phase = .open
        watcher?.removeFromSuperview()
        watcher = nil
        if let window = webView.window {
            let chain = Responder()
            chain.preview = self
            chain.window = window
            chain.nextResponder = window.nextResponder
            window.nextResponder = chain
            self.chain = chain
        }
        // Closed (Esc, its button): the look ends there and then, so a
        // click straight after opens a new one.
        closing = NotificationCenter.default.addObserver(
            forName: NSWindow.willCloseNotification, object: panel, queue: .main
        ) { [weak self] _ in
            MainActor.assumeIsolated { self?.close() }
        }
        // The panel has its files before it shows. Shown first, it stood
        // empty ("No items selected") at the frame it had, the corner of
        // the screen on a run's first look, until they came (0.39.3 and
        // earlier).
        panel.updateController()
        // Whoever the panel found, these are the files it was opened for.
        if panel.dataSource !== self {
            panel.dataSource = self
            panel.delegate = self
        }
        panel.reloadData()
        panel.currentPreviewItemIndex = index
        if !panel.isVisible { hold(panel, for: items.indices.contains(index) ? items[index].previewItemURL : nil) }
        panel.makeKeyAndOrderFront(nil)
        return true
    }

    /// The longest the panel is kept clear for its picture (`hold`).
    static var placeMost: Duration = .milliseconds(1500)

    /// Quick Look opens its panel at its own size while it draws the
    /// picture, a spinner in it, and then sizes it to the picture: from
    /// the middle of the screen, or from where the panel was left, it grew
    /// or shrank. What it draws is kept clear until the panel has the
    /// picture's size (`holds`), so it shows once, where it stays; at most
    /// for `placeMost`.
    private func hold(_ panel: QLPreviewPanel, for file: URL?) {
        guard let file, let picture = Self.pixelSize(of: file),
              let frame = panel.contentView?.superview ?? panel.contentView else { return }
        let fits = { [weak panel] () -> Bool in
            guard let panel, let screen = panel.screen ?? NSScreen.main else { return false }
            return Self.holds(panel.frame.size, picture: picture, within: screen.visibleFrame.size)
        }
        frame.alphaValue = 0
        cleared = frame
        // Quick Look puts it on the screen once it has something to draw,
        // at that thing's size, and sizes it again for the picture.
        let changes = [NSWindow.didChangeOcclusionStateNotification, NSWindow.didResizeNotification,
                       NSWindow.didMoveNotification]
        placing = changes.map { name in
            NotificationCenter.default.addObserver(forName: name, object: panel, queue: .main) { [weak self, weak panel] _ in
                MainActor.assumeIsolated {
                    guard let self, let panel, panel.occlusionState.contains(.visible), fits() else { return }
                    self.placed(panel)
                }
            }
        }
        showing = Task { @MainActor [weak self, weak panel] in
            try? await Task.sleep(for: Self.placeMost)
            guard !Task.isCancelled, let self, let panel else { return }
            self.placed(panel)
        }
    }

    /// What the panel draws shows.
    private func placed(_ panel: QLPreviewPanel) {
        showing?.cancel()
        showing = nil
        for one in placing { NotificationCenter.default.removeObserver(one) }
        placing = []
        cleared?.alphaValue = 1
        cleared = nil
    }

    /// Whether a panel of `size` is the one Quick Look gives a picture of
    /// `picture` pixels: the picture at its size inside the panel's edges
    /// (its bar and margins, no more than 40 by 80 points, and no narrower
    /// than 440 for a small one), or scaled down to fit a screen of
    /// `screen`. Its own size while it draws is not.
    static func holds(_ size: CGSize, picture: CGSize, within screen: CGSize) -> Bool {
        guard picture.width >= 1, picture.height >= 1 else { return false }
        let edges = CGSize(width: 40, height: 80)
        if size.width >= picture.width, size.height >= picture.height,
           size.width <= max(picture.width + edges.width, 440), size.height <= picture.height + edges.height {
            return true
        }
        // Scaled down: the same shape, filling the screen one way.
        let low = max((size.width - edges.width) / picture.width, (size.height - edges.height) / picture.height)
        let high = min(size.width / picture.width, size.height / picture.height, 1)
        return low <= high && (size.width >= screen.width * 0.8 || size.height >= screen.height * 0.8)
    }

    static func pixelSize(of file: URL) -> CGSize? {
        guard let source = CGImageSourceCreateWithURL(file as CFURL, nil),
              let properties = CGImageSourceCopyPropertiesAtIndex(source, 0, nil) as? [CFString: Any],
              let width = properties[kCGImagePropertyPixelWidth] as? Int,
              let height = properties[kCGImagePropertyPixelHeight] as? Int else { return nil }
        return CGSize(width: width, height: height)
    }

    func numberOfPreviewItems(in panel: QLPreviewPanel!) -> Int { items.count }

    func previewPanel(_ panel: QLPreviewPanel!, previewItemAt index: Int) -> QLPreviewItem! {
        items.indices.contains(index) ? items[index] : nil
    }
}
#endif
