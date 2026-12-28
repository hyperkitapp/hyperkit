// What a page tells the app when it changes without a page load (the
// protocol's section 5, "Pages that change without a page load"). The app
// sees a document WebKit loads; a visit a script makes, it has to be told of.
//
// This is the whole of what an adapter for a framework is: call these as the
// framework works. `hyperkit/turbo` is one, for Turbo. In a browser they do
// nothing a page can see: they say things on the window that only the app
// listens for.
//
//   import {starting, navigated, stopped} from "hyperkit/navigation"
//
//   router.on("start", () => starting())
//   router.on("done", () => { navigated(); stopped() })
//   router.on("error", () => stopped())
//
// The events carry LiveView's names (`phx:navigate` and the two
// `phx:page-loading-*`), because the app heard them from LiveView first and
// a name on the wire is forever. Nothing else about them is LiveView's.

const say = (name, detail) => window.dispatchEvent(new CustomEvent(name, {detail}))

// A change is on its way, so the app does not show the page half drawn.
// `kind` is "redirect" for a visit and "submit" for a form being sent.
export const starting = (kind = "redirect") => say("phx:page-loading-start", {kind})

// The new page is in the document: the app reads its bar, tabs and
// presentation again.
//
// `head`: whether the document's <head> is the new page's. A framework that
// swaps the head (Turbo) says true, and a `shell:present` or `shell:sheet`
// meta there speaks for the page now in view. One that leaves the old head
// in place says false, and the app takes those metas out.
// `back`: whether this went back to a page that was already seen.
export const navigated = ({href = location.href, head = true, back = false} = {}) =>
  say("phx:navigate", {href, patch: head, pop: back})

// The change is over, whether it worked or not.
export const stopped = () => say("phx:page-loading-stop")

// A screen that is covered lets go of its connection, and takes it back when
// it shows again. Give the two functions; the app calls them. Only the first
// to ask is heard: a page has one live connection as far as the app knows.
export const connection = ({disconnect, connect}) => {
  if (window.liveSocket) return false
  window.liveSocket = {disconnect, connect}
  return true
}

// A click on a link that says how it opens, so the app takes it as it takes
// a tap, and a browser follows it.
export const press = (present, href, also) => {
  const a = document.createElement("a")
  a.href = href
  a.setAttribute("data-shell", present)
  a.hidden = true
  also?.(a)
  document.body.appendChild(a); a.click(); a.remove()
}
