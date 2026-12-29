// Walks the site as a person would, in a page that has the app's own scripts
// in it, and sends back what the app was told at each step. The Ruby
// package's walk (ruby/test/support/driver.js) is this, with Turbo.
import {Socket} from "phoenix"
import {LiveSocket} from "phoenix_live_view"
import {fromServer} from "hyperkit/shell"

const token = document.querySelector("meta[name=csrf-token]").content
const liveSocket = new LiveSocket("/live", Socket, {params: {_csrf_token: token}})
liveSocket.connect()
window.liveSocket = liveSocket
fromServer()

const told = window.__told
const wait = ms => new Promise(done => setTimeout(done, ms))
const until = async (ready, what) => {
  for (let i = 0; i < 100; i++) { if (ready()) return; await wait(50) }
  throw new Error("waited five seconds for " + what)
}
const state = () => told.filter(m => m.kind === "state").at(-1)
const path = () => location.pathname + location.search
const since = (mark, kind) => told.slice(mark).filter(m => m.kind === kind)
const loading = mark => since(mark, "loading").map(m => m.on ? "start:" + m.reason : "stop")
const text = id => document.getElementById(id)?.textContent.trim()
const click = id => () => document.getElementById(id).click()
const connected = () => liveSocket.isConnected() && !!document.querySelector("[data-phx-main].phx-connected")

// What the app knows of the page in view, once it has settled.
const seen = async () => {
  await wait(500)
  const s = state(), url = new URL(s.url)
  return {
    path: url.pathname + url.search,
    present: s.values.present,
    title: s.values.title,
    tabs: (s.tabs || []).map(t => t.id),
    header: s.header && s.header.title
  }
}

// A step LiveView takes over its socket: what the app heard while it ran.
const live = async act => {
  const mark = told.length
  const moved = new Promise(done => addEventListener("phx:navigate", ({detail}) => done(detail), {once: true}))
  act()
  const {patch, pop} = await moved
  const page = await seen()
  return {...page, patch: !!patch, pop: !!pop, loading: loading(mark), asked: since(mark, "navigate").length}
}

// A step the app takes for itself: what it was asked, and that the page stayed.
const taken = async act => {
  const mark = told.length, was = path()
  act()
  await wait(700)
  const asked = since(mark, "navigate").map(m => ({present: m.present, path: new URL(m.href).pathname, href: m.href}))
  return {asked, stayed: path() === was}
}

const run = async () => {
  if (sessionStorage.getItem("walked")) throw new Error("the document was loaded again at " + path())
  sessionStorage.setItem("walked", "1")
  await until(connected, "LiveView to connect")

  const result = {}
  result.first = await seen()

  result.sheetLink = await taken(click("sheet"))
  result.deeperLink = await taken(click("deeper"))

  result.patch = {...await live(click("unread")), filter: text("filter")}
  result.inPlace = await live(click("flow"))
  result.back = {...await live(() => history.back()), filter: text("filter")}

  result.go = await live(() => window.__lvShellGo(location.origin + "/threads/7"))
  result.home = await live(() => window.__lvShellGo(location.origin + "/"))

  document.getElementById("bump").click()
  await until(() => text("count") === "1", "the server to answer a click")
  result.event = text("count")

  result.close = await taken(click("close"))
  result.outside = await taken(click("outside"))

  let mark = told.length
  document.getElementById("action").click()
  await wait(500)
  result.action = since(mark, "action").map(m => m.name)

  // A covered screen lets go of its socket, and takes it back.
  mark = told.length
  window.liveSocket.disconnect()
  await wait(500)
  result.covered = {connected: liveSocket.isConnected(), loading: loading(mark)}
  mark = told.length
  window.liveSocket.connect()
  await until(connected, "LiveView to connect again")
  document.getElementById("bump").click()
  await until(() => Number(text("count")) > 0 && document.querySelector("[data-phx-main].phx-connected"), "a click after connecting again")
  await wait(300)
  result.uncovered = {path: path(), count: text("count"), tabs: ((await seen()).tabs)}

  result.classes = [...document.documentElement.classList]
  return result
}

run().catch(error => ({error: String(error && error.stack || error)}))
  .then(result => fetch("/__result", {method: "POST", body: JSON.stringify(result)}))
