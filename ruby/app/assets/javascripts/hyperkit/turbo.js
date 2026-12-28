// Hyperkit for Turbo: the few lines that let the app follow a page Turbo
// changes without a page load (the protocol's section 5, "Pages that change
// without a page load", and section 7, "Rails").
//
//   import "@hotwired/turbo-rails"
//   import "hyperkit/turbo-rails"        // this file, started with Turbo's cable
//
// or, with Turbo and no Rails:
//
//   import {start} from "hyperkit/turbo"
//   start()
//
// In a browser it does nothing a page can see: it says things on the window
// that only the app listens for. It is `hyperkit/navigation`, called as Turbo
// works; an adapter for another framework is the same few lines.
//
// What it says, and when:
//
//   a visit starts (a link, a redirect, back)   phx:page-loading-start {kind: "redirect"}
//   the new page is in the document             phx:navigate {href, patch: true, pop}
//                                               phx:page-loading-stop
//   a form is sent, and answered                phx:page-loading-start {kind: "submit"}, then -stop
//   a request fails                             phx:page-loading-stop
//
// `patch` is true because Turbo has already made the document's <head> the
// new page's: a `shell:present` or `shell:sheet` meta there speaks for the
// page now in view, and must stay. (With `patch: false` the app takes those
// metas out, as it must for a framework that leaves the old <head> in place.)
//
// A screen that is covered lets go of its connection, and takes it back when
// it shows again: the app calls `window.liveSocket.disconnect()` and
// `.connect()`. Given Turbo's `cable`, this puts those two at that name, over
// the Action Cable connection Turbo Streams use. A page that says it morphs
// (`<meta name="turbo-refresh-method" content="morph">`) is refreshed when it
// comes back, so what it missed while away is on it; `refresh: false` leaves
// that to you.
//
// The server can close a page or open an address outside, as Turbo Streams
// (`Hyperkit::Streams.close`, `.open_outside`).

import {starting, navigated, stopped, connection, press} from "hyperkit/navigation"

let started = false

const morphs = () => !!document.querySelector('meta[name="turbo-refresh-method"][content="morph"]')

export const start = ({Turbo = window.Turbo, cable, refresh = true} = {}) => {
  if (started) return
  started = true

  // The first turbo:load is the document WebKit loaded, which the app saw.
  let first = true
  let back = false

  document.addEventListener("turbo:visit", ({detail}) => {
    back = detail?.action === "restore"
    starting("redirect")
  })

  document.addEventListener("turbo:load", () => {
    if (first) { first = false; return }
    navigated({head: true, back})
    back = false
    stopped()
  })

  document.addEventListener("turbo:submit-start", () => starting("submit"))
  document.addEventListener("turbo:submit-end", () => stopped())
  document.addEventListener("turbo:fetch-request-error", () => stopped())

  if (cable) {
    // Only a connection this let go of is taken back, and only one with
    // something listening is let go of: a page with no streams opens none.
    let away = false
    connection({
      disconnect: () => cable.getConsumer().then(consumer => {
        if (!consumer.subscriptions.subscriptions.length) return
        away = true
        consumer.disconnect()
      }),
      connect: () => cable.getConsumer().then(consumer => {
        if (!away) return
        away = false
        consumer.connect()
        if (refresh && morphs()) Turbo?.session?.refresh?.(location.href)
      })
    })
  }

  if (Turbo?.StreamActions) {
    Turbo.StreamActions.shell_close = function () {
      press("dismiss", this.getAttribute("to") || "/")
    }
    Turbo.StreamActions.shell_open = function () {
      const url = this.getAttribute("url") || ""
      if (/^https:\/\//.test(url)) press("external", url, a => { a.target = "_blank"; a.rel = "noopener" })
    }
  }
}
