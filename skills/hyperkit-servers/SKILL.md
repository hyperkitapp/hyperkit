---
name: hyperkit-servers
description: Use when adding or changing a server package (the Elixir package, the Ruby gem, a new one for another runtime), writing an adapter for a framework that changes pages without a page load, or deciding how two panes of one window should stay in step. Covers the layers a package is built in, what each runtime is expected to do, and the checks that keep one package from breaking another.
---

# Server packages

The contract is `docs/protocol.md`. A server package is a convenience over it:
nothing a package does may be something the markup, a header or a few lines of
script could not. If a server needs the package to speak the protocol, the
protocol is wrong; fix that first.

## Layers

A package is built in layers, each needing only the ones beneath. An app takes
as many as it has use for. The Ruby gem (`ruby/README.md`) is the worked
example:

| Layer | What it knows | Ruby | Elixir |
|---|---|---|---|
| The language | who is asking (the app? which build?), the declarations as data | `hyperkit` | `Hyperkit.Shell` |
| The web server | a request and a response: the client once per request, headers, the scripts and styles, the probe's endpoint | `hyperkit/rack` | `Hyperkit.Probe.Plug`, `priv/static` |
| The framework | templates and controllers: helpers, components, where assets are found | `hyperkit/rails` | `Hyperkit.Components` |
| The page changer | when the page has changed without a page load | `hyperkit/turbo` (JavaScript) | LiveView says it itself |

Put a thing in the lowest layer that can hold it. A helper that needs only a
user agent does not belong in the framework's layer.

The page's scripts are layered the same way. `hyperkit/navigation` is the
whole of what an adapter says (`starting`, `navigated`, `stopped`,
`connection`); `hyperkit/turbo` is that, called as Turbo works. A new
framework's adapter is those calls and nothing in Swift.

## Meet the runtime where it is

Do not write to the weakest server. Each runtime does what it does well, and
the protocol is the floor under all of them:

- **Full page loads** (any server): markup and headers only. No script.
- **A page changer with no live connection** (Turbo Drive, htmx): an adapter
  on `hyperkit/navigation`. Panes are pages of their own, kept in step on the
  device (`hyperkit/panes`).
- **A live connection per page** (LiveView; Turbo Streams or page refreshes
  over Action Cable): the server is the source of what is true, and each pane
  hears it on its own connection. The device's bus is then only for what
  happens in a moment.

## Two panes, in step

Each pane is a web view with a page of its own. In a browser the same parts
are one document. Decide, for each thing they share, which bus carries it:

- **What is true** (what is selected, a count, a new row): the server's. Every
  pane that shows it subscribes. Under LiveView that is PubSub; under Rails a
  broadcast page refresh or a stream.
- **What happens in a moment on one device** (typing in a sidebar's search
  field, a file dropped on a row): the app's bus, `shellBus`. `tell` in
  `hyperkit/panes` says it the same way in a browser, where it is delivered on
  the one document, so a page is written once.
- **A row lit for the page in view**: neither. The main page knows; it tells
  the pane (`followRows`). A pane that has just loaded asks, because a message
  nobody was listening for is gone.

A pane that needs the page beside it to render is not ready to be a pane
(the protocol, "Panes are a leaky abstraction").

## Versions

The app, the Elixir package and the Ruby gem are one version, released
together, and built and tested against each other at it (CI fails when they
differ). A server pins its package; the app's build is pinned to nothing, since
apps already installed keep the build they have. So the rule runs one way: a
server may be newer than an app. `X-Shell-Minimum-Build` is how a server stops
serving a build too old for it. If the packages ever stop moving together,
each will need to say the oldest app it speaks to; today the changelog does.

## Checks, every change

1. **The shared files are one file.** `shell.js`, `purchases.js` and
   `shell.css` are kept in each package and may not differ
   (`ruby/test/assets_test.rb`). Change one, copy it over the other, and walk
   both servers. New script that only one package needs goes in a new file.
2. **`conformance/` is read by every package's suite.** A case added for one
   runtime is answered by all of them.
3. **Run every package's tests**, not only the one you changed:
   `cd elixir && mix test`, `cd ruby && bundle exec rake test`. Each suite
   boots a small site of its own runtime (`elixir/test/support/site.ex` with
   LiveView, `ruby/test/support/site.rb` with Turbo) and walks it in Chrome
   with the app's own page scripts, read out of `Sources/Hyperkit`. A change
   to the bridge is therefore run against both runtimes. When the bridge
   gains something a runtime depends on, add a step to that runtime's walk
   (`test/support/driver.js`) and break the bridge once on purpose to see the
   step fail. A new server package brings a site and a walk of its own.
4. **Nothing in Swift names a framework.** If a server needs the app to behave
   differently, it says so in the protocol, for every server.
5. **Walk it in an app** (`hyperkit-verify`), on a root, a pushed screen, a
   sheet and a pane, and say in the package's README what was walked and what
   was not.

## Traps a first Rails walk found

- A page that is only the sidebar marks nothing `data-shell-sidebar`; the
  app's rule for a page shown in part hides everything on it.
- An iPad window under 768 points has the app's bar and a split around a page
  marked `shell-native`. Do not hide by `shell-native` something the bar is
  not drawing, or show by it something the bar is.
- More than four items push an iPad's section switch out of the bar.
- The app comes back to the page it was on. Install it again for a clean walk.
