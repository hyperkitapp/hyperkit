# Changelog

Each release is a git tag. Newest first. The commit a tag points at has the
long version. A release sets the same version in `elixir/mix.exs` and
`elixir/package.json`; CI fails when they differ.

## 0.51

- **0.51.0** Everything opened for the first time takes one round trip. The
  spare screen of 0.50.0 served a phone's list alone; a page pushed, and a
  sheet and a popover, still made a connection and loaded a document. All of
  them take their screen from one place now, on an iPad and a Mac too, and a
  sheet's or popover's link gets the finger-down head start a pushed one had.
  A row picked in a list moves the screen within a quarter of a second
  whether or not its page has come. A live navigation is reported once its
  page is in: it was read a moment before, so the bar heard of an empty page
  first. A sheet or popover should say it is one in its markup
  (`data-shell-present`), or it is loaded twice. An iPad that ran short of
  memory gets its spare back when the app does.

## 0.50

- **0.50.0** A page picked in a phone's list for the first time opens about as
  fast as one opened before. A spare screen is kept connected on the list's
  address, and goes to the page picked over that connection, where a new
  screen made a connection, a document and its scripts first. The walk has
  `pick:/path`, which opens the list and presses a row. Nothing on the wire
  changes.

## 0.49

- **0.49.1** A page picked in a phone's list slides in with no blank before
  it. The page was waited for twice, side by side, and the window stood empty
  for the frames between the two.
- **0.49.0** Quicker to show, calmer when the connection is poor. A page
  loaded off screen is shown as soon as it is ready: its report after
  connecting waited for a frame that a page in no window never draws, so each
  was held for the whole of `connectionLimit`, which is now 0.1s. A screen
  that is covered keeps its connection for 30 seconds (`coveredLimit`), so
  going back to it has nothing to reconnect. A page that reloads itself and
  cannot reach its server stays on screen with one line over it, where the
  offline card took its place. Nothing on the wire changes.

## 0.48

- **0.48.1** A press on what a picture's page offers (`data-shell-actions`)
  fades the viewer where it stands and clicks the page's element once it is
  gone. It flew the picture back to its place and clicked at once, and the
  page's change under the flight stuttered on a phone. Nothing on the wire
  changes.
- **0.48.0** Notifications nobody on the way can read. In an app that names a
  keychain group for them, `window.shellNotifications` asks the person and
  gives the page's server where to send and a key of this device's own; what
  is sealed with it is opened on the device before it is shown
  (`HyperkitNotices`), and taken back when it is over. A push service that
  does not answer is said to be so after ten seconds. Earlier builds, a
  Mac's and browsers have no such object.

## 0.47

- **0.47.0** What can be done with a picture. A picture names links and
  buttons of its own page (`data-shell-actions`, their ids), and the viewer on
  an iPhone or iPad shows them as buttons under it while it is in view; a
  press closes the viewer and clicks that element in the page. A Mac's Quick
  Look panel shows none. Earlier builds and browsers read nothing of it.

## 0.46

- **0.46.0** Every pane comes back when the server does. A screen that failed
  for want of the server is tried again as soon as the server answers any
  other screen of the same origin, in any window: a page that loads, or a
  socket that is back. Coming back online tried only the main screens, once,
  so a sidebar or an inspector could keep "Can't reach" beside a page that
  worked. While every screen has failed, one asks now and then (after 3
  seconds, then less often, up to every 30), so a server that was down is
  found with nobody pressing Try again. Nothing on the wire changes.
- The Elixir package's tests walk a small LiveView site in a browser with the
  app's own page scripts, as the Ruby package's walk a Turbo one: a patch, a
  live redirect, the way back, the app's own go, the server's close, open and
  action, and a covered screen's socket. A change to the bridge that LiveView
  cannot follow now fails in CI. Nothing in the app or either package changes.
- **Requests without a page.** `ShellSession` makes requests as the person
  signed in to the pages, by borrowing the web views' cookies, for code that
  has no page: an App Intent run by Siri or Shortcuts, a widget. `get` asks
  for a page in another format (words to say, a PDF), `submit` fills in a
  page's own form, hidden token included, and a refusal carries the server's
  words for Siri to say. A server adds no route and no token; the protocol's
  "Requests without a page" says what to answer. Walked on a simulator from
  an app's own code; not yet run by Siri on a device.
- **Ruby: Rack, Rails and Turbo.** `ruby/` is a gem, `hyperkit-ruby`, in
  layers that each need only the ones beneath. Plain Ruby: `Hyperkit::Client`
  (is this the app, which build) and the declarations as attribute hashes.
  Rack: a middleware that puts the client in the env and the oldest build
  served on every response, the scripts and styles for an app with no asset
  pipeline, the probe's endpoint. Rails: view helpers, `shell_present`,
  importmap pins. Turbo: `hyperkit/turbo` tells the app when Turbo has changed
  the page and puts Action Cable's connection where a covered screen lets go
  of it. `hyperkit/navigation` is the interface that adapter is written with,
  for a framework that has none; `hyperkit/panes` keeps a sidebar pane of its
  own page in step with the page beside it. Run in a browser with Turbo 8 and
  the app's own page scripts, and walked in the app on iPhone and iPad
  simulators with one Rails app.
- The protocol says what `patch` means for a framework that replaces the
  `<head>`: Turbo says `patch: true`. The adapter this page suggested for
  Rails said `false`, which made the app take a Turbo page's own
  `shell:present` out, so a flow in a sheet closed on its second page.
- `conformance/` holds the cases every server package answers the same way.
  The Elixir and Ruby suites both read them. Nothing in the app or the Elixir
  package changes.

## 0.45

- **0.45.1** A microphone that will not open no longer ends the app. When a
  device changed as dictation began, AVFAudio raised an exception, which Swift
  cannot catch, and the app quit. It is caught now: dictation tries once more
  with a new engine, then the system's own microphone, and otherwise says it
  has none. The levels in the choice of microphone are guarded the same way.
  Nothing on the wire changes.
- **0.45.0** The bar follows a live page that changes in place. A label, an
  icon, an address or the text of a title changed with nothing added or
  removed was not seen, and the native bar went on saying the old one until
  something else on the page changed. A page that never rests (an answer
  being written) is read at least every 600 ms, where it used to wait for a
  pause.
- On a Mac, files dropped on a page from another app bring its
  window to the front, as a click in it would, so what is typed next goes to
  the page. AppKit leaves the other app in front.

## 0.44

- **0.44.1** On a phone a title with a mark (`data-shell-mark`) starts at the
  bar's leading edge, right after the button there, and runs up to the page's
  own items. A plain title, and a sheet's, stay centred. Nothing on the wire
  changes.
- **0.44.0** On an iPhone or iPad a tap on the status bar takes the page to its
  top, and so does a double tap on the bar. It works for a page that scrolls
  inside an element too. The element hears `shell:top` first and can prevent
  it. An older app never sends it.

## 0.43

- **0.43.1** Double-clicking a Mac window's bar zooms the window anywhere along
  it, or does what the person chose in System Settings. Beside the bar's items
  the click used to go through to the page underneath.
- The sidebar's fold button waits for the page. At launch it stood alone in the
  bar of an empty window. Nothing on the wire changes.
- **0.43.0** A Mac window is titled by the tab in view. Every tab lives on in
  the one window, and one left behind could keep its own title there.
- `shellWalk` drives a debug build from its launch line: open a page, press
  something, change tab, size the window, take a picture, say what the bar
  holds. For a script or an agent; an app no longer writes its own. A release
  build never reads it.
- Nothing on the wire changes.

## 0.42

- **0.42.0** An app can add extensions of its own:
  `configuration.extensions`. What only one product wants to give its pages
  lives in that product's repository, and is offered beside dictation and
  purchases. Its `kind` has a hyphen in it. Nothing on the wire changes.
- A page is on screen sooner. Since 0.38.2 one that was ready was held until
  its live connection was up, for as long as 0.9s, which a page a network
  away used in full every time. It now waits 0.2s for that at most
  (`ShellStackModel.connectionLimit`).

## 0.41

- **0.41.1** On an iPad the section switch is back in the middle of the
  toolbar. 0.35.6 took it away with the bar's second title, which left no
  way to another section from a wide window.
- **0.41.0** Less for each app to write.
  - The app: a link off your origin opens in the system's browser without
    `openExternally` being set (it did nothing). `ShellConfiguration.bundleBuild`
    is the app's own build number, for `build`.
  - The server: `Hyperkit.Shell.close/2` closes the sheet or screen a finished
    LiveView is in, `open_outside/2` opens an https address, and `at_least?/2`
    asks for a build. `hyperkit/shell` has `closePage`, `fromServer` and
    `onMessage`, and `settle` brings back a page an iPad's keyboard panned out
    of sight. `hyperkit/shell.css` hides what the app draws.
  - Nothing on the wire changes.

## 0.40

- **0.40.0** On a phone, a popover opened from the bar (the title's or a trailing
  item's) is a sheet that rises from the bottom, the window's width and as
  tall as its page; a long page opens at half the screen and pulls up to all
  of it. It was a popover hung from the bar. An iPad and a Mac keep the
  popover. A server changes nothing.

## 0.39

- **0.39.4** A Mac Quick Look panel opens once, where it stays. It was put
  on the screen before it had its files, so it stood empty at the frame it
  had (on a run's first look, the corner of the screen) and then moved; and
  Quick Look then showed its own loading size before the picture's. The
  panel now has its files before it shows, and what it draws is kept clear
  until it has the picture's size, at most a second and a half.

- **0.39.3** On a Mac the pressed fill of a trailing column's view sits evenly
  inside the toolbar's glass, as far from its ends as from its top and bottom.
  It lay against the glass's leading edge when the first view was pressed, and
  against its trailing edge for the last.

- **0.39.2** Back in a wide Mac window shows the screen beneath every time.
  The split's main column showed a pop to a screen that was itself pushed
  as nothing: the popped page stayed, its ‹ still there, and the next ‹ went
  past the screen that should have shown. A Mac's split now shows the top
  screen alone, with no stack in it. ⌘[ goes back too.

- **0.39.1** The view a trailing column shows is pressed in the toolbar by a
  soft fill in the bar's own ink, not the accent filled in: on is quiet, as
  a Mac's toolbar shows a control that is on.

- **0.39.0** A trailing column can have views: inspector items with a
  `data-shell-pane` are drawn in a wide window as one group of buttons that
  pick the page the inspector shows and, pressed again, put it away, as
  Keynote's do. `data-shell-toolbar="compact"` keeps an item to a phone's bar.

- A deeper link with no `data-shell` starts loading as the finger comes down,
  as a link that says `push` does. A link that says `window` is no longer
  given the system's press-and-hold callout, which had no preview in it.
  `ShellScreen.reconnecting` is gone: nothing drew it, and the page's own UI
  words a reconnect. An `action` message is read for its name alone (#76).

## 0.38

- **0.38.19** A picture opens in a Mac Quick Look panel at the size Quick
  Look gives the file, not the size of the page's smaller copy. The copy
  shown while the file loads stands in at the file's width, which the page
  states in `srcset`. 0.38.15's 85% frame is gone: Quick Look shrank the
  panel back to the copy as soon as the copy loaded.

- **0.38.18** In wide windows the inspector toggle has its own glass button
  beside the page's toolbar actions.

- **0.38.17** A toolbar item can open a popover anchored to its button,
  with a chevron on text buttons. Mac titles have more room beside the
  sidebar, and a reopened inspector keeps the page's current background.

- **0.38.16** Dictation's page module has `settle()`, for a form to call
  before it sends: the last words said are still being turned into text when
  Send is pressed, and the message went without them. It waits, for at most
  1.5 seconds, until the engine has caught up, and does not wait when it
  already has.

- **0.38.15** Pictures open in a large, centered Quick Look panel on the Mac.
  Resizing the panel still works while browsing a gallery.

- **0.38.14** On Mac, pages can open a local File in Quick Look before
  uploading. File previews use the response length for progress when
  WebKit has no total.

- **0.38.13** Repeated page edits such as live transcripts no longer ask the
  window to lay out unchanged controls on each report.

- **0.38.12** An open drawer in landscape fills the strip beside the camera
  with the page background. Its controls stay in the safe area.

- **0.38.11** A phone drawer fills the screen vertically again. Its bottom
  controls stay visible and the closed drawer stays hidden in landscape.

- **0.38.10** A slow sidebar no longer hides a ready main page. Pages can
  appear while resources finish loading, and a missing first report or a
  failed sheet destination now offers a way to retry.
  A closed drawer no longer covers toolbar buttons on a landscape iPhone.

- **0.38.9** Nothing scrolls under a Mac's toolbar at all: 0.38.8's fade sat
  inside the bar and left rows half-seen beside the window's buttons.
- **0.38.8** The fade under a Mac's toolbar starts at the window's top: 0.38.7
  hid twice the bar's height, cutting off the top of the page.
- **0.38.7** On a Mac, a page that runs under the toolbar (a split's sidebar
  or inspector) fades out under it as it scrolls, as a native list does,
  instead of sitting over the window's buttons.
- **0.38.6** `ShellScreen.reconnecting` is back: an app reads it to look for
  another way to its server when a page's socket drops (0.38.5 had taken it
  out as unread).
- **0.38.5** A tab gone to for the first time on a slow connection shows the
  same indicator while it waits for its page, not the window's blank colour.
- **0.38.4** A page on its way is never a blank. After 0.7 s a screen, sheet
  or popover still waiting for its page shows the platform's indicator, and
  after 6 s a line saying it is still loading.
- **0.38.3** A portrait iPad keeps its sidebar beside the page, and the page
  is as wide as the split leaves it. It had been held to 768 points and
  clipped on both sides.
- **0.38.2** A window's first page is shown once it has drawn, not as it
  loads. A main pane is no longer left empty when its page is the first to
  name a sidebar.
- **0.38.1** On an iPad the user agent says iPad after the build, so a server
  can tell the tablet from a computer.
- **0.38.0** A window has a kind. The app is handed a `ShellWindowRequest`
  (the page, main or page, and the window that asked) where it was handed a
  bare URL.

## 0.37

- **0.37.0** A sidebar pane's items stand in the toolbar over its column. The
  pane's page declares them in its header and is marked `shell-pane-items`,
  so it hides its own copy.

## 0.36

- **0.36.6** A page's `confirm()` and `alert()` show the system's alert on the
  page's window. Before, every `confirm()` was answered no with nothing shown.
- **0.36.5** A link that says `data-shell="window"` opens a window for that
  page alone, with the columns its own page declares.
- **0.36.4** Tapping an `<img>` outside a link or button opens the app's
  viewer on it. Decorative pictures open nothing.
- **0.36.3** Tapping a file to look at on an iPhone or iPad opens the viewer at
  once on the picture the page already drew. The file takes its place when it
  is in.
- **0.36.2** A phone's drawer is told where the main screen is, as a split's
  sidebar is.
- **0.36.1** Dictation that follows the person to another page ticks again on
  an iPhone and an iPad. Its end tone plays only when the person ended it.
- **0.36.0** The bar is the app's on every window, never the page's.
  `widePageChrome` and `pageUnderBar` are gone.

## 0.35

- **0.35.6** An iPad whose pages are their own chrome keeps the bar over a page
  split into columns.
- **0.35.5** A phone's drawer stays in the window when slid away, so iOS no
  longer ends its page first when memory runs short.
- **0.35.4** A screen on view shows its page again. An iPad's split no longer
  leaves its main column white.
- **0.35.3** A pop in a wide Mac window's split shows the screen beneath again.
- **0.35.2** A file to look at shows it is coming, with a ring that fills as
  it arrives.
- **0.35.1** `ShellStackModel.movePlace(in:from:to:)` carries a remembered
  place to another origin.
- **0.35.0** A page can sell through the App Store with
  `window.shellPurchases`. The server verifies the signed transaction.

## 0.34

- **0.34.2** Quick Look's files are the page's web view's own downloads, so
  they carry its cookies and trust.
- **0.34.1** Quick Look fetches a page's files with the screen's own trust in
  its server, so a pinned certificate no longer refuses every file.
- **0.34.0** The page's half adds `shell.js` with `settle()` and
  `openOutside()`. `dictation.js` exports `keepListening`, `saidSince` and
  `sharesMicrophone`.

## 0.33

- **0.33.4** A picture's copies are asked for by width, `?w=480`.
- **0.33.3** A picture's smaller copy is sized by width, its height in
  proportion, as a srcset promises.
- **0.33.2** A title with a mark beside it is centred as one block.
- **0.33.1** The document's scroll view is no longer held at rest. A page that
  fits its window puts itself back.
- **0.33.0** On iPhone and iPad a page that fits its window is held still.

## 0.32

- **0.32.0** A sleeping device cuts the microphone. A phone stays awake while
  it listens.

## 0.31

- **0.31.1** A wide window ignores scrolling, so its inspector no longer
  jumps. A pane is painted behind with its own page's colour.
- **0.31.0** Panes give way to the page, and the bus hears only screens in
  view.

## 0.30

- **0.30.1** A mark is sized as an image on a Mac, so a narrow window's menu
  shows it small.
- **0.30.0** A wide window's page may draw its own title
  (`data-shell-title-drawn`).

## 0.29

- **0.29.1** A wide window's title waits until it knows where it belongs. The
  sidebar's edge is kept across launches.
- **0.29.0** A web popover can have a page of its own (`popovertarget` with
  `data-shell` and `data-shell-href`).

## 0.28

- **0.28.1** A wide window's title leads, over the content it names, and no
  longer jumps on every switch.
- **0.28.0** A page loaded ahead of being shown never takes dictation. The
  tones are heard with AirPods and the ring switch off.

## 0.27

- **0.27.1** A press on `data-shell-feedback` is felt.
- **0.27.0** Pictures open in a viewer that pages, zooms and drags down to
  close. Other files stay in Quick Look.

## 0.26

- **0.26.2** A flick down closes Quick Look on iOS 18 and later.
- **0.26.1** Quick Look opens out of the picture pressed, and a flick sends it
  back.
- **0.26.0** `configuration.trustServer`.

## 0.25

- **0.25.0** A wide window's title is centred over the page's columns when no
  section switch takes the middle.

## 0.24

- **0.24.0** A link that says preview shows its file in Quick Look, with the
  page's other such files beside it.

## 0.23

- **0.23.2** Dictation lives through a passing interruption. A page on an
  iPhone leaves the audio session alone.
- **0.23.1** Dictation is felt and heard on an iPhone.
- **0.23.0** Dictation in a browser can hand the page to the app.

## 0.22

- **0.22.2** A Mac sheet's close button stands in the sheet's bar.
- **0.22.1** Dictation ends itself after three minutes without a word.
- **0.22.0** Extensions: a seam for what the app adds to HTML. Dictation is
  the first.

## 0.21

- **0.21.0** A link can ask for a window of its own
  (`data-shell="window"`). A Mac opens one. Anywhere else it is a sheet.

## 0.20

- **0.20.3** Dictation keeps hearing when the system stops its microphone
  mid-session.
- **0.20.2** Dictation opens a microphone off the main thread.
- **0.20.1** A Mac app that may not open files answers a file button with
  nothing chosen, instead of crashing.
- **0.20.0** Dictation lists the microphones, pins one, and measures each.

## 0.19

- **0.19.4** Dictation never sticks preparing.
- **0.19.3** Dictation comes back to the screen a person returns to.
- **0.19.2** Dictation keeps going through a page load or a brief audio
  interruption.
- **0.19.1** Dictation leaves Bluetooth headphones playing.
- **0.19.0** Dictation follows the person from screen to screen.

## 0.18

- **0.18.2** Dictation never turns AirPods into a telephone.
- **0.18.1** Dictation goes on in the background and through a reload.
- **0.18.0** A page can turn speech into text on the device:
  `window.shellDictation` and `shell:dictation` events.

## 0.17

- **0.17.1** A fit sheet changes height once, when it stands still, and never
  from the keyboard.
- **0.17.0** Performance probes run only where they should and judge frames by
  the right rate.

## 0.16

- **0.16.0** A page can hide the bar while it is on top:
  `<nav data-shell-tabs="hidden">`.

## 0.15

- **0.15.0** A page in a sheet can ask for a sheet only as tall as itself.

## 0.14

- **0.14.0** An Elixir package gives Phoenix apps the server's side of
  Hyperkit.

## 0.13

- **0.13.0** A page can ask the app how its screen performs.

## 0.12

- **0.12.5** A sheet's close stands apart from the page's own action.
- **0.12.4** A page's file input opens the Open panel on a Mac.
- **0.12.3** Opening a phone's drawer puts the keyboard away.
- **0.12.2** A Mac window under the bar has no line across its top.
- **0.12.1** A Mac window whose page runs under the bar keeps no title bar
  line.
- **0.12.0** A Mac's page can run under the window's toolbar.

## 0.11

- **0.11.0** A held link that stands for a file has Open and Share under its
  preview.

## 0.10

- **0.10.0** A held link previews where it goes. A tapped preview opens in the
  screen that was previewed.

## 0.9

- **0.9.0** A link that says download is fetched and handed to the system.

## 0.8

- **0.8.0** A new root loads off screen and is shown once it has drawn.

## 0.7

- **0.7.0** A tab keeps the roots it has shown. An iPad's wide window can be
  the page's own chrome. A sheet there is titled by its header.

## 0.6

- **0.6.1** A title's mark stays beside it.
- **0.6.0** A lone tab draws no bar. A header item can ask for the wide
  toolbar. Sheets and popovers carry the tint.

## 0.5

- **0.5.1** The tab bar folds on a scroll inside the page.
- **0.5.0** A shell can drop the bar WebKit puts above the keyboard.

## 0.4

- **0.4.0** A cold start restores the tab's root and the top screens pushed
  over it. A restored place that no longer answers is dropped.

## 0.3

- **0.3.0** Warm popovers and sheets: a landing pops back to a screen that
  already shows it, and a title that opens a sheet or popover wears a chevron.

## 0.2

- **0.2.0** `configuration.openWindow`, `configuration.authenticate` and
  `ShellStackModel.stop()`. Native chrome takes the page's `accent-color`.

## 0.1

- **0.1.2** The bar holds the tabs a page declares.
- **0.1.1** A screen the stack lets go of is freed.
- **0.1.0** Hyperkit: native chrome for LiveView apps, declared by the server.
