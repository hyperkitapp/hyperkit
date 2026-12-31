# Extensions

An extension adds something to HTML that a browser cannot do, or cannot do
well, on the device: speech to text with the device's own models is the
first. A page finds one the way it finds a browser feature, by looking for
its object on `window`; in a browser, and in an app that cannot offer it,
there is nothing there and the page shows nothing.

```js
if (window.shellDictation) { /* offer a microphone */ }
```

An extension is four parts that ship together, in this repository:

| Part | Where | What it is |
|---|---|---|
| The native half | `Sources/Hyperkit/Extensions/<Name>/` | a `ShellExtension`: what the app does when a page asks |
| The page's object | the extension's `script` | `window.shell<Name>`, put on the page at the document's start |
| The wire | `docs/protocol.md`, a section of its own | the object's methods and the `shell:<kind>` events: the contract |
| The page's half | `elixir/priv/static/`, imported as `hyperkit/<name>` | a module that turns the wire into UI a page can use in a line |

## The native half

```swift
@MainActor
public protocol ShellExtension: AnyObject {
    static var kind: String { get }                          // "dictation": forever
    nonisolated static func available(in bundle: Bundle) -> Bool
    static var script: String { get }                        // window.shellDictation
    init(page: WKWebView)
    func receive(_ message: [String: Any])                   // {kind: "dictation", op, ...}
    func shown()                                             // its screen is back in view
}
```

- **On where the app can offer it.** `available(in:)` reads what the app
  already declares: dictation is on when the Info.plist says why the app uses
  the microphone, notifications in an iPhone or iPad app that names a
  keychain group for them, purchases in any app bundle (a `.app`) with a bundle
  identifier, which is what the App Store knows it by. There is no setting to turn one on. A built-in extension is
  listed in `ShellExtensions.builtIn`; every screen gets the available ones.
- **One per screen, state per app.** Each screen has its own instance, which
  speaks for that screen's page. What the whole app has once (a microphone, a
  camera) is the extension's to keep in a static, and it decides which page
  hears it: dictation's one session follows the person from screen to screen
  (`claim`, `handoff`, `shown`).
- **The screens and the stack know only the protocol.** A message whose
  `kind` is an extension's goes to it; a screen coming back into view calls
  `shown()` on each. Nothing in `ShellScreen` or `ShellStack` names an
  extension.
- **A page loaded ahead of time waits to be shown.** A screen made before
  anyone sees it (a link's finger-down head start, a held link's preview, a
  warm destination) is `offstage`: what its page says to an extension is kept,
  and handed over, in order, followed by `shown()`, when the screen is shown.
  Otherwise a hidden copy of the next page took what belonged to the page in
  front (dictation's session, from a finger resting on a row).

## The wire

The page's object posts `{kind, op, id?, ...}` to the shell's message handler
(`window.webkit.messageHandlers.shell`). The app answers with window events
named `shell:<kind>`, the `detail` naming its `type`. A request that wants an
answer carries an `id`, and the event that answers carries it back; the page's
object turns that into a promise. The `<html>` element gets the class
`shell-<kind>`, so CSS can show a control with no script.

Every name on the wire is forever: the object, its methods, the event, each
`type` and field, the class. Add; never rename or remove.

## The page's half

The wire is enough for any page. The module is what makes it a line of code
for the common case, and is where a page's behaviour (drawing the words,
keys, a picker) is written once:

```js
import {dictate} from "hyperkit/elixir/priv/static/dictation.js"
```

It ships in the Phoenix package (`elixir/`). Installed from GitHub (the
`sparse: "elixir"` dependency), the package sits at `deps/hyperkit/elixir`, so
a Phoenix app with `NODE_PATH` set to its `deps` (the default) imports it by
that path; its stylesheet is beside it (`dictation.css`). `elixir/package.json`
exports the short names (`hyperkit/dictation`) for an install at the package's
root. A form that sends calls `settle()` first: the engine hears a moment
after the person speaks, so the last words are still being turned into text
when Send is pressed. It returns `null` when there is nothing to wait for and
otherwise a promise that settles when the engine has caught up (at most 1.5
seconds); submit again then, and call `sent()` as the form goes. An older
module has no `settle`: a page that checks for it and sends at once keeps
working. The module names no app: what is an app's own
(where a draft is kept, a mark in a sidebar, its colours) comes in through
options and hooks. Its stylesheet is what the UI needs to work plus a plain
look; an app restyles it.

## An app's own

What only one product wants stays in that product's repository. Its app writes
a `ShellExtension` as above and names it before it makes the stack:

```swift
configuration.extensions = [LabelPrinter.self]
```

- **Its `kind` has a hyphen in it** (`acme-printer`), which no name of
  Hyperkit's ever has, so neither can take the other's messages, now or in a
  later release. One without a hyphen is not offered.
- The object, the event and the class follow the kind: `window.acmePrinter`,
  `shell:acme-printer`, `shell-acme-printer`. They are a contract between that
  app and its server, and are as permanent there as Hyperkit's are here.
- An app that only needs to act on a link, with nothing to answer the page,
  wants an interceptor (`configuration.interceptors`), not an extension.

When a second app wants it unchanged, it moves here and becomes a built-in
one, under a name of its own.

## Adding a built-in one

1. The native half under `Sources/Hyperkit/Extensions/<Name>/`, conforming to
   `ShellExtension`, added to `ShellExtensions.builtIn`.
2. A section in `docs/protocol.md`: the object, the events, what a browser and
   an older app do.
3. A contract test in `Tests/HyperkitTests/ContractTests.swift`: the object is
   on the page where the app can offer it and absent where it cannot, and
   each request is answered.
4. The page's half in `elixir/priv/static/<name>.js` (and `.css`), exported
   from `elixir/package.json`.
5. Walked on a device: the simulator has no real microphone, camera or
   sensors. See `skills/hyperkit-extension`.
