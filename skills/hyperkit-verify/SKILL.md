---
name: hyperkit-verify
description: Use after any change to a Hyperkit app or to the server pages it shows, before calling the work done. Walks protocol section 9 in a simulator and the same pages in a browser, says what to screenshot and what needs a real device.
---

# Verifying a Hyperkit app

Tests prove the contract; this proves the app. Build and launch the current
code first: an app already on the simulator may be older than the source.

## In a simulator (phone, then iPad or Mac)

Walk `docs/protocol.md` section 9, in order, and screenshot each:

1. A page with no declarations loads, and its links work.
2. The tab bar (if any) is native, and the web's own is hidden on a phone.
3. Each tab keeps its place when you switch away and back.
4. A sheet link opens a sheet; its last page closes it and the screen beneath
   shows the landing.
5. Back from a pushed screen returns to the one beneath, scrolled where it was.

(Item 6, the same pages in a browser, is the next section.) Then the app's own parts:

- On a large phone open and close the drawer, then rotate both ways.
  With the drawer open, check the background behind the status bar and
  home indicator and the entire bottom action. A clip meant for the
  leading edge can also cut off both ends of the page.
  In both landscape orientations compare pixels inside the leading safe
  inset with the open drawer background. Use a contrasting main page.
  Close and reopen at each orientation and rotate back to portrait.
  Check the leading toolbar button, both safe edges and the width of the
  main page. An inline sidebar must stay hidden even above 767 points.
- The header: title and line in the bar, not over the back button when long;
  page buttons drawn as toolbar buttons.
- Open a popover from a trailing item, change the label, dismiss it and
  reopen. Check that it stays under the button. A browser popover with a
  native destination should open only once.
- The title's switcher, if any: opens at once; choosing an item does not add
  a back button.
- Held links: a link that says how it opens previews its page when pressed
  and held, opens there when the preview is tapped, and opens nothing when
  let go (see `hyperkit-held-links` for the full walk).
- Scroll down, then tap the status bar; again, then double-tap the title. Both
  go to the top, on a root, a pushed screen, a sheet and a page that scrolls
  inside an element. One tap on the bar moves nothing.
- Light and dark: the bar's colours, `accent-color` tint, the launch colour.
- A wide window (iPad landscape or Mac): the toolbar has the title, the
  sections and every item the page declares; no header of the page's shows.
- Panes, if the page declares them (`data-shell-pane`), on a Mac or a
  full-width iPad:
  - delay only the sidebar response for seven seconds on first launch. The main page should be usable while the sidebar shows progress, with no shift when it arrives.
  - three columns, and the page's own copies hidden from the first frame;
  - a sidebar row takes the main pane there in place, and the inspector
    follows the main page;
  - drag the window narrower by hand: the inspector goes, then the sidebar
    folds, and the main pane keeps its title; widen and they come back;
  - scroll the main pane up and down: no column moves;
  - fold the sidebar: the page's title clears the window's buttons;
  - close the inspector, switch appearance and reopen it. In both directions
    check the strip behind the toolbar buttons against the pane below it.
    WebKit's under-page colour can stay fixed while the body changes.
  - a message on `shellBus` from the sidebar arrives in the main pane.

The simulator's appearance setting changes what the bar draws: a page that
does not follow dark mode looks wrong in a dark simulator. Check the setting
before calling a colour a bug.

## By script

A debug build walks itself from its launch line (0.43.0), so an agent with no
hands can do it. Put `.shellWalk(model)` on the app's `ShellStack`, once; a
release build never reads the argument. Then, on a Mac:

```sh
"MyApp.app/Contents/MacOS/MyApp" -walk "size:1280x820; open:/threads; tap:New thread; wait:1; shot:/tmp/new.png; report"
```

(a sandboxed app writes its pictures only inside its container,
`~/Library/Containers/<bundle id>/Data/tmp/`), and in a simulator:

```sh
xcrun simctl launch --console-pty <device> <bundle id> -walk "open:/threads; report"
```

| Step | Does |
|---|---|
| `open:/path` | loads a path of the origin in the main screen, and waits for it |
| `sheet:/path` | presents it as a sheet, and waits for it |
| `tab:id` | opens a tab, by its `data-shell-tab`, and waits for it |
| `tap:words` | presses the first link or button in the top page with those words, that `aria-label`, or that `#id`; a picture by its `#id`, which opens the viewer; and, while the viewer is open, what it offers for the picture in view (`data-shell-actions`), by its words |
| `item:id` | presses an item of the bar, by its `data-shell-item` |
| `pick:/threads/9` | pulls in the list to the left (a phone), presses its link to that path, and says how long the page took |
| `back` | closes the top screen |
| `wait:2` | waits, in seconds: after a `tap`, whose page the walk does not wait for |
| `size:1280x820` | sizes the window (a Mac) |
| `appearance:dark` | or `light` |
| `shot:/tmp/a.png` | writes a picture of the window |
| `report` | prints the top page's title and address, and the window's title and bar |

Each line it prints on stderr starts with `WALK`; the last is `WALK done`,
and the app stays open. `still loading`, `nothing to tap` or `stopped` is
a step that did not do its work: read those before the pictures. A picture is made by the
app itself, so it needs no leave to record the screen; it shows no other
window and no system alert. `tap` clicks in the page, which is not a finger:
check a gesture, a held link or the keyboard by hand.

## In a browser

Open the same pages at phone width (about 390px) and desktop width:

- Nothing native-only shows: no hidden navs, no empty headers.
- Every link works as a link; warm and menu links go to real pages.
- Screenshot both widths next to the app's.

If a change made the web differ, undo it.

## What a simulator cannot show

Say these were not checked unless a device was used:

- Real network conditions: a slow or dropped connection, the reconnect.
- Background suspension timing, push notifications, the badge.
- Sign-in flows that hand off to the system (Sign in with Apple, passkeys).
- Performance on an older phone, and memory with warm screens open.
- App Store and TestFlight builds (see `hyperkit-ship`).
- The keyboard moving the document: what WebKit does to a web view's scroll
  view when a field is focused, and anything native that holds or restores
  it. A hold of the document's scroll view passed every simulator check and
  on a phone left the field at the top over a blank page (0.33.0, pulled in
  0.33.1). Ship such a change only after a device walk.

## Report

List what was walked, with the screenshots, what failed, and what was not
verified and why.
