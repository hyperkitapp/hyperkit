// Walks the site as a person would, in a page that has the app's own scripts
// in it, and sends back what the app was told at each step.
import {Turbo} from "@hotwired/turbo"
import {start} from "hyperkit/turbo"

const cableLog = []
const consumer = {
  subscriptions: {subscriptions: []},
  disconnect: () => cableLog.push("disconnect"),
  connect: () => cableLog.push("connect")
}
start({Turbo, cable: {getConsumer: async () => consumer}})

const told = window.__told
const wait = ms => new Promise(done => setTimeout(done, ms))
const once = name => new Promise(done => document.addEventListener(name, done, {once: true}))
const state = () => told.filter(m => m.kind === "state").at(-1)
const path = () => location.pathname
const since = (mark, kind) => told.slice(mark).filter(m => m.kind === kind)

// What the app knows of the page in view, once it has settled.
const seen = async () => {
  await wait(400)
  const s = state()
  return {
    path: new URL(s.url).pathname,
    present: s.values.present,
    title: s.values.title,
    tabs: (s.tabs || []).map(t => t.id),
    header: s.header && s.header.title
  }
}

// A step that ends in a Turbo visit: what the app heard while it ran.
const visit = async act => {
  const mark = told.length
  const loaded = once("turbo:load")
  act()
  await loaded
  const page = await seen()
  return {...page, loading: since(mark, "loading").map(m => m.on ? "start:" + m.reason : "stop")}
}

// A step the app takes for itself: what it was asked, and that the page stayed.
const taken = async act => {
  const mark = told.length, was = path()
  act()
  await wait(700)
  const asked = since(mark, "navigate").map(m => ({present: m.present, path: new URL(m.href).pathname || m.href, href: m.href}))
  return {asked, stayed: path() === was}
}

const click = id => () => document.getElementById(id).click()

const run = async () => {
  if (sessionStorage.getItem("walked")) throw new Error("the document was loaded again at " + path())
  sessionStorage.setItem("walked", "1")
  if (document.readyState !== "complete") await new Promise(done => addEventListener("load", done, {once: true}))

  const result = {}
  result.first = await seen()
  result.firstLoading = since(0, "loading").length

  result.sheetLink = await taken(click("sheet"))
  result.deeperLink = await taken(click("deeper"))

  result.inPlace = await visit(click("flow"))

  const mark = told.length
  const answered = once("turbo:submit-end")
  document.getElementById("form").requestSubmit()
  await answered
  result.invalid = {...await seen(), alert: document.querySelector("[role=alert]")?.textContent,
    loading: since(mark, "loading").map(m => m.on ? "start:" + m.reason : "stop")}

  result.next = await visit(click("next"))
  result.back = await visit(() => history.back())

  result.landing = await visit(() => {
    document.querySelector("#form input").value = "Lamp"
    document.getElementById("form").requestSubmit()
  })

  result.go = await visit(() => window.__lvShellGo(location.origin + "/"))
  result.method = await visit(click("archive"))
  result.methodAsked = since(0, "navigate").filter(m => /archive/.test(m.href || "")).length

  result.close = await taken(() => Turbo.renderStreamMessage('<turbo-stream action="shell_close" to="/"></turbo-stream>'))
  result.outside = await taken(() => Turbo.renderStreamMessage('<turbo-stream action="shell_open" url="https://example.org/docs"></turbo-stream>'))
  result.insecure = await taken(() => Turbo.renderStreamMessage('<turbo-stream action="shell_open" url="http://example.org/docs"></turbo-stream>'))

  // A covered screen lets go of its connection, and takes it back.
  await window.liveSocket.disconnect()
  await window.liveSocket.connect()
  result.quiet = [...cableLog]
  consumer.subscriptions.subscriptions.push({})
  await window.liveSocket.connect()
  await window.liveSocket.disconnect()
  await window.liveSocket.disconnect()
  await window.liveSocket.connect()
  await window.liveSocket.connect()
  result.listening = [...cableLog]

  result.classes = [...document.documentElement.classList]
  return result
}

run().catch(error => ({error: String(error && error.stack || error)}))
  .then(result => fetch("/__result", {method: "POST", body: JSON.stringify(result)}))
