// What the panes of a window need of each other (the protocol's "Panes" and
// "The bus between panes"): `tell`, one way to say something to another pane
// that also works in a browser, and `followRows`, which keeps a sidebar that
// is a page of its own in step with the page beside it.
//
// A sidebar pane stays loaded while the main pane moves, so it never hears
// from the server which of its rows is the page now in view, or that a row
// was added. The main page knows both: it carries the same rows in its own
// copy of the sidebar. This has the main page tell the pane, and the pane
// follow:
//
//   import {followRows} from "hyperkit/panes"
//   followRows({rows: "a[data-sidebar-row]"})
//
// Call it once, on both pages. `rows` is a selector for the links that are
// the sidebar's rows, on the main page's copy and on the pane's page alike.
// A row is current when it says `aria-current` (any value); the pane's rows
// are given `aria-current="page"` to match, so style that.
//
// * The main page says its rows, and which are current, whenever it changes.
// * The pane asks when it loads: what was said before it was listening is
//   not kept for it.
// * A pane whose rows are not the main page's (one was added, renamed or
//   removed) loads itself again, by `reload`.
//
// `changed` is the event that says the document is a new page: Turbo's
// "turbo:load" by default; "DOMContentLoaded" with no Turbo, "phx:navigate"
// under LiveView. In a browser, and on a phone, there is no pane and nothing
// is said.
import {onMessage} from "hyperkit/shell"

// Say something to another part of the window, wherever that part is.
//
//   import {tell} from "hyperkit/panes"
//   import {onMessage} from "hyperkit/shell"
//
//   input.addEventListener("input", () => tell("main", "search", {q: input.value}))   // the sidebar
//   onMessage("search", ({q}) => show(q))                                             // the main page
//
// In the app the sidebar and the main page are two web views, and this goes
// between them on the app's bus. In a browser they are one document, and the
// same message is delivered on that document, so the page is written once.
// `to` is "main", "sidebar", "inspector" or "*".
//
// One difference to write for: in a browser the part that spoke hears itself,
// since it is the same document. A listener that would mind checks who it is.
export const tell = (to, name, detail = {}) => {
  if (window.shellBus) return window.shellBus.post(to, name, detail)
  window.dispatchEvent(new CustomEvent("shell:message", {detail: {from: "page", name, detail}}))
  return Promise.resolve()
}

let following = false

export const followRows = ({
  rows,
  changed = "turbo:load",
  reload = () => window.Turbo ? window.Turbo.visit(location.href, {action: "replace"}) : location.reload()
}) => {
  if (following || !rows) return
  following = true

  const all = () => [...document.querySelectorAll(rows)]
  const href = row => row.getAttribute("href")
  // The main page is the one that says where its sidebar's own page is.
  const main = () => !!document.querySelector("[data-shell-sidebar][data-shell-pane]")
  const bus = () => window.shellBus

  const say = () => {
    if (!main()) return
    bus()?.post("sidebar", "hyperkit:rows", {
      all: all().map(href),
      current: all().filter(row => row.hasAttribute("aria-current")).map(href)
    })
  }

  const ask = () => {
    if (!main() && all().length) bus()?.post("main", "hyperkit:rows?", {})
  }

  const arrive = () => { say(); ask() }
  addEventListener(changed, arrive)
  if (document.readyState !== "loading") arrive()

  onMessage("hyperkit:rows?", say)
  onMessage("hyperkit:rows", ({all: theirs = [], current = []} = {}) => {
    if (main()) return
    if (theirs.join("\n") !== all().map(href).join("\n")) return reload()
    all().forEach(row => current.includes(href(row))
      ? row.setAttribute("aria-current", "page")
      : row.removeAttribute("aria-current"))
  })
}
