// Hyperkit's page helpers that are not a feature of their own: small pieces
// every page in the shell (and its browser twin) ends up needing.
//
//   import {settle, openOutside, closePage, fromServer, onMessage} from "hyperkit/shell"

// A page that fills its window never scrolls, but WebKit moves the document
// to bring a field being typed in above the keys, and leaves it moved
// afterwards: a blank band under the page, or, where the window already
// ends at the keys (the app, a home-screen web app), the field at the top
// of the screen over a blank page. This puts the document back.
//
//   settle({page: ".h-page", pinned: () => html.classList.contains("app")})
//
// `page`: a selector for the element that fills the window; nothing is done
// on a page without one. `pinned`: whether the window already ends where
// the keys begin (the document is put back even while a field is focused);
// by default, inside the app. Where not pinned (a browser), the document is
// put back only once no field is focused.
//
// An iPad's docked keyboard can also pan the page wholly out of sight: WebKit
// then says the window is 0 tall and scrolled to 0, so there is nothing to
// scroll back from. Where pinned, with a field focused, the document is given
// one real scroll step and put back.
//
// A native hold of the document's scroll view in place of this passed every
// simulator check and failed on a phone (0.33.0, pulled in 0.33.1).
export const settle = ({page, pinned = () => !!window.webkit?.messageHandlers?.shell} = {}) => {
  const put = () => {
    const moved = scrollY || visualViewport?.offsetTop
    if (!moved || !page || !document.querySelector(page)) return
    if (pinned() || !document.activeElement?.matches("input, textarea")) scrollTo(0, 0)
  }
  let recovering = false
  const recover = () => {
    if (recovering || innerHeight || !page || !pinned()) return
    if (!document.activeElement?.matches("input, textarea")) return
    const height = document.querySelector(page)?.offsetHeight
    if (!height) return
    const root = document.documentElement, was = root.style.minHeight
    recovering = true
    root.style.minHeight = (height + 2) + "px"
    scrollTo(0, 1)
    requestAnimationFrame(() => {
      scrollTo(0, 0)
      root.style.minHeight = was
      recovering = false
    })
  }
  addEventListener("resize", () => { recover(); requestAnimationFrame(put) })
  visualViewport?.addEventListener("resize", recover)
  addEventListener("scroll", put, {passive: true})
  visualViewport?.addEventListener("scroll", put)
  visualViewport?.addEventListener("resize", put)
  addEventListener("focusin", () => setTimeout(put, 50))
  addEventListener("focusout", () => setTimeout(put, 50))
  return put
}

// Open an https address outside: the app hands it to the system's browser,
// a browser opens a new tab. Done by clicking a link that says so
// (data-shell="external"), so it is one way of opening, the same as a tap.
export const openOutside = url => {
  if (!/^https:\/\//.test(url || "")) return false
  press("external", url, a => { a.target = "_blank"; a.rel = "noopener" })
  return true
}

// This page is finished: in the app whatever holds it closes (a sheet, a
// popover, the screen pushed for it, its own window), and with nothing to
// close, or in a browser, the page goes to `to`. A click on a link that says
// data-shell="dismiss", so it is the same as the person's own way out.
export const closePage = (to = "/") => press("dismiss", to)

// The server says either of those (`Hyperkit.Shell.close/2` and
// `Hyperkit.Shell.open_outside/2`, LiveView events). Call once, in app.js.
export const fromServer = () => {
  addEventListener("phx:shell-close", ({detail}) => closePage(detail?.to))
  addEventListener("phx:shell-open", ({detail}) => openOutside(detail?.url))
}

// Hear one message on the bus between a window's panes (the protocol's "The
// bus between panes"): `heard(detail, from)`. The last one said before this
// page was listening is heard at once, unless it carried files, which are not
// kept. Returns a function that stops it. In a browser nothing is ever heard.
//
//   onMessage("main", ({url}) => light(new URL(url).pathname))
export const onMessage = (name, heard) => {
  const on = ({detail: message}) => { if (message?.name === name) heard(message.detail, message.from) }
  addEventListener("shell:message", on)
  const last = window.shellBus?.last?.[name]
  if (last?.detail != null) on({detail: last})
  return () => removeEventListener("shell:message", on)
}

const press = (present, href, also) => {
  const a = document.createElement("a")
  a.href = href
  a.setAttribute("data-shell", present)
  a.hidden = true
  also?.(a)
  document.body.appendChild(a); a.click(); a.remove()
}
