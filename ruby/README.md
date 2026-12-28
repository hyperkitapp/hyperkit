# Hyperkit for Ruby

The server's side of [Hyperkit](../README.md) for Ruby: plain Ruby, any Rack
app, Rails, and the adapter that lets the app follow
[Turbo](https://turbo.hotwired.dev).

Hyperkit's protocol is attributes, meta tags and headers, and a server needs no
library to speak it. This gem holds the few things a server does with code
rather than markup, in layers. Each is one `require` and needs only the ones
above it, so an app takes as much as it has use for:

| Layer | `require` | Needs | What it has |
|---|---|---|---|
| Ruby | `hyperkit` | nothing | `Hyperkit::Client` and `Hyperkit::Shell`: whether a request is from the app, and which build. `Hyperkit::Attributes`: the tabs, the header, the menu, the panes, as hashes of attributes for anything that writes tags (Phlex, ViewComponent, a string) |
| Rack | `hyperkit/rack` | a Rack app | `Hyperkit::Middleware`: the client in the env, the oldest build served on every response. `Hyperkit::Assets`: the gem's JavaScript and CSS, for an app with no asset pipeline. `Hyperkit::Probe`: taking and keeping the performance probe's reports |
| Rails | `hyperkit/rails` | Rails | `Hyperkit::Helpers` in every view, `Hyperkit::Controller` in every controller, the scripts and styles in the asset pipeline and importmap-rails |
| Turbo | `hyperkit/turbo` | nothing | `Hyperkit::Streams`: closing a page and opening an address outside, as Turbo Streams. Its JavaScript, `hyperkit/turbo`, is the one part a Turbo app cannot do without |

The JavaScript is layered the same way:

| Module | What it is |
|---|---|
| `hyperkit/navigation` | the three things any framework's adapter tells the app: a change is starting, the new page is in, it is over. Write an adapter for another framework with it |
| `hyperkit/turbo`, `hyperkit/turbo-rails` | that adapter for Turbo, and the same started with turbo-rails' Action Cable connection |
| `hyperkit/shell` | page helpers every app ends up needing: closing a page, opening outside, the bus between panes |
| `hyperkit/panes` | what panes need of each other: `tell`, one way to say something to another pane that also works in a browser, and `followRows`, which keeps a sidebar that is a page of its own in step with the page beside it |
| `hyperkit/purchases` | buying through the App Store |

**What has been run.** The app's own page scripts, Turbo 8 and `hyperkit/turbo`
are run together in a browser on every change (`test/turbo_test.rb`): a visit,
a form that comes back with errors, a redirect, back, a link that names a
method, and the links the app takes for itself. One Rails app with Turbo 8,
Phlex views and importmap-rails has been walked in the app on an iPhone and an
iPad simulator and opened on a Mac: the tabs, screens pushed from a list, the
bar's buttons, and a sidebar pane that is a page of its own, kept in step with
`hyperkit/panes`. Not yet walked in an app: sheets, forms, Turbo Streams over
Action Cable, the Rack layer under anything but Rails, and any of it on a
device.

## Install

```ruby
# Gemfile
gem "hyperkit-ruby", github: "hyperkitapp/hyperkit", glob: "ruby/*.gemspec"
```

The gem lives in the `ruby/` folder of the Swift package's repository and takes
its version from the same release tag; add `tag:` once a release has it. It has
no dependencies of its own. It loads every layer the app can use: Rack and
Turbo always, Rails where Rails is. To take fewer, say which:
`gem "hyperkit-ruby", ..., require: "hyperkit/rack"`.

The app, the Elixir package and this gem are released together, at one
version, and are built and tested against each other at that version. Keep a
server's gem at or behind the oldest build of the app it still serves
(`minimum_build`, below): a newer server speaks to an older app, since nothing
on the wire is ever renamed or removed, but an app older than a declaration
ignores it.

## Rack

```ruby
# config.ru, or a Sinatra, Roda or Hanami app
require "hyperkit/rack"

Hyperkit.product = "MyAppShell"                     # the app's userAgentProduct

use Hyperkit::Middleware, minimum_build: 12         # the oldest build still served
map("/hyperkit") { run Hyperkit::Assets.new }       # shell.css, turbo.js and the rest
```

```ruby
client = env["hyperkit.client"]
client.app?            # false in a browser
client.at_least?(14)   # for something an older build has not got
```

```erb
<link rel="stylesheet" href="/hyperkit/shell.css">
<script type="importmap"><%= JSON.generate(imports: Hyperkit::Assets.importmap("/hyperkit")) %></script>
<nav <%= Hyperkit::Attributes.tabs.map { |name, value| %(#{name}="#{value}") }.join(" ") %>>
```

A site of full page loads needs no script at all: the app sees every page
WebKit loads. Use the middleware, the attributes and `shell.css`.

## Turbo

```js
// app/javascript/application.js
import "@hotwired/turbo-rails"
import "hyperkit/turbo-rails"
```

With importmap-rails the names are pinned for you. With Turbo and no Rails,
serve the scripts with `Hyperkit::Assets` (above) and start it yourself:

```js
import {start} from "hyperkit/turbo"
start()          // or start({cable}) with Turbo's cable
```

With a bundler, take `turbo.js` and `navigation.js` from
`app/assets/javascripts/hyperkit` and point `hyperkit/navigation` at the
second.

In a browser it does nothing a page can see. In the app:

| Turbo does | The app is told | So that |
|---|---|---|
| starts a visit (a link, a redirect, back) | `phx:page-loading-start` | a page on its way is not shown half drawn |
| puts the new page in the document | `phx:navigate`, `phx:page-loading-stop` | the bar, the tabs and the presentation are read again from the new page |
| sends a form, and hears back | the same start and stop | a form that comes back with errors is read again at once |

It also does three things a Turbo app would otherwise have to work out:

- **A covered screen lets go of its connection.** The app tells a screen that is
  covered, or in a tab that is not selected, to disconnect, and to connect again
  when it shows. `hyperkit/turbo-rails` answers with the Action Cable connection
  Turbo Streams use. A page with no streams opens none.
- **A page that morphs is current when it comes back.** Broadcasts sent while a
  screen was away are gone. A page that says
  `<meta name="turbo-refresh-method" content="morph">` is refreshed when it
  reconnects. A page that does not morph is left alone, since a refresh would
  empty a half-filled form; `start({cable, refresh: false})` turns it off.
- **The server can close a page.** `render turbo_stream: Hyperkit::Streams.close(orders_path)`
  closes the sheet, popover or screen the page is in (and in a browser goes to
  that path). `Hyperkit::Streams.open_outside(url)` opens an https address in
  the system's browser. Most flows need neither: redirect to a page that does
  not say `sheet`, and the sheet closes.

### What is different under Turbo

- **Say a page's presentation in the page.** `X-Shell-Present` is read from a
  response WebKit loads. A Turbo visit is a fetch, which the app never sees.
  `shell_present :sheet` in the controller says it both ways, and
  `hyperkit_meta_tags` in the layout's `<head>` writes the page's half.
- **Turbo and the app do not fight over a link.** A link that says how it opens
  (`data-shell="sheet"`), and a link deeper than the page it is on, is the
  app's: Turbo never sees the click. Every other link is Turbo's, and the app
  follows the visit. `data-shell="inline"` hands a deeper link back to Turbo.
- **A link with `data-turbo-method` is never pushed.** It is Turbo's to send.

## Another framework

`hyperkit/turbo` is `hyperkit/navigation` called as Turbo works. An adapter for
anything else that changes the page without a page load is the same few lines:

```js
import {starting, navigated, stopped} from "hyperkit/navigation"

router.on("start", () => starting())                 // or starting("submit") for a form
router.on("done", () => { navigated(); stopped() })   // navigated({head: false}) if the old <head> stays
router.on("error", () => stopped())
```

`connection({disconnect, connect})` hands the app the page's live connection,
to let go of while its screen is covered.

## Markup

Every declaration is in [the protocol](../docs/protocol.md). The helpers write
its attributes and nothing else:

```erb
<%# app/views/layouts/application.html.erb %>
<head>
  <%= hyperkit_meta_tags %>
  <%= stylesheet_link_tag "hyperkit/shell" %>
</head>
<body>
  <%= shell_tabs class: "tabbar" do %>
    <%= shell_tab "Shop", id: "shop", icon: "basket", href: shop_path, current: current_page?(shop_path) %>
    <%= shell_tab "Orders", id: "orders", icon: "shippingbox", href: orders_path, current: current_page?(orders_path) %>
  <% end %>

  <%= shell_header class: "page-header" do %>
    <%= shell_title "Fruit" %>
    <%= shell_item "New list", item: "add", icon: "plus", href: new_list_path, present: :sheet %>
  <% end %>
```

`hyperkit/shell.css` is the CSS every app writes: your header hidden where the
app draws its bar, your tabs under a phone's tab bar, your columns where a wide
window draws panes. A browser sets none of its classes.

| Helper | Writes |
|---|---|
| `shell_tabs`, `shell_tab` | `<nav data-shell-tabs>` and its links |
| `shell_header`, `shell_title`, `shell_subtitle`, `shell_mark`, `shell_item` | the page's header, and the buttons the bar draws |
| `shell_menu`, `shell_menu_group`, `shell_menu_item` | the title's menu |
| `shell_link` | a link that says how it opens: `present: :sheet` |
| `shell_sidebar`, `shell_inspector` | the page's columns, and panes |
| `shell_probe_tags` | the probe's meta tags |
| `hyperkit_meta_tags` | what the controller said of the page |

Outside Action View, `Hyperkit::Attributes` has the same declarations as hashes:

```ruby
# Phlex
nav(**Hyperkit::Attributes.tabs) do
  a(**Hyperkit::Attributes.tab(id: "shop", icon: "basket", href: shop_path, current: true)) { "Shop" }
end
```

## The controller

```ruby
class BillingController < ApplicationController
  shell_present :sheet                       # every page of the flow
  shell_present :sheet, sheet: :fit, only: :confirm

  def show
    @legacy = !shell_at_least?(14)           # false in a browser
  end
end
```

`shell_app?`, `shell_build` and `shell_at_least?` are in views too. Name your
app's product once, as the app's `userAgentProduct` says it:

```ruby
# config/initializers/hyperkit.rb
Hyperkit.product = "MyAppShell"
```

`shell_minimum_build 12` is the oldest build of the app the server still
serves; an older one shows an update card.

`shell_client` is the same client the Rack layer makes
(`shell_client.at_least?(14)`), in controllers and views. To say the minimum
build once for the whole app instead of per controller:
`config.middleware.use Hyperkit::Middleware, minimum_build: 12`.

## A sidebar of its own

On an iPad and a Mac the app draws the page's sidebar as a native column
(the protocol's "Panes"). The efficient way is a page that renders the
sidebar and nothing else:

```ruby
# Every page: its own copy of the sidebar, for a browser, saying where the pane's page is
aside(**Hyperkit::Attributes.sidebar(pane: sidebar_path)) { rows }

# The pane's page, at sidebar_path: the rows and nothing else
nav { rows }      # each row: a(href:, data: {sidebar_row: true, shell: "push"})
```

```js
import {followRows} from "hyperkit/panes"
followRows({rows: "a[data-sidebar-row]"})
```

`followRows` keeps the pane's current row lit as the main pane moves, and
loads the pane again when its rows change. What a first walk in the app
found, each of which cost a blank or doubled screen:

- **The pane's own page marks nothing `data-shell-sidebar`.** That attribute
  is for a page that carries a sidebar beside its content. On a page that is
  only the sidebar, the app's rule for "the same page, shown in part" hides
  everything.
- **A row says `data-shell="push"`** to open in the main pane.
- **The pane hears nothing said before it loaded.** The main page's first
  message is gone by the time the pane listens, so the pane asks.
  `followRows` does.
- **Do not hide by `shell-native` what the bar already draws.** An iPad window
  under 768 points wide has the app's bar and a split, on a page marked
  `shell-native`. A button marked `data-shell-toolbar="only"` is drawn in the
  bar and stays in the page there. Put every button the bar should have in the
  header as an item, and hide the header under `.shell-toolbar`.
- **Four items fit beside an iPad's section switch.** More push the switch out
  of the bar. Keep the rare ones in a menu in the page.
- **The app comes back to the page it was on.** A walk that needs a clean
  start installs the app again.

### One page talking to another

A search field in the sidebar that fills the main pane as a person types is
two web views in the app and one document in a browser. `tell` is one way to
say it in both:

```js
import {tell} from "hyperkit/panes"
import {onMessage} from "hyperkit/shell"

field.addEventListener("input", () => tell("main", "search", {q: field.value}))   // in the sidebar
onMessage("search", ({q}) => Turbo.visit(`/search?q=${encodeURIComponent(q)}`, {action: "replace"}))   // in the main page
```

In the app it goes over the app's bus between the panes; in a browser it is
delivered on the one document. Use it for what happens in a moment on one
device. What is true (what is selected, what changed) belongs to the server:
a Turbo page refresh or a stream reaches every pane, each of which is a page
with its own connection. `tell` has not yet been walked in an app.

## The probe

```ruby
# config/routes.rb
mount Hyperkit::Probe::App.new(
  store: Hyperkit::Probe::FileStore.new(path: Rails.root.join("tmp/probes/reports.jsonl"))
) => "/probe"
```

and `<%= shell_probe_tags "/probe" %>` on the pages to measure, in development.
`GET /probe` gives back the newest report for each page. The protocol's "How a
screen performs" has the report's keys.

## Not here yet

- **Pictures at the size the screen needs** (`Hyperkit.Images` in the Elixir
  package). Active Storage variants and `image_tag ..., srcset:` do this in
  Rails.
- **Dictation's page half** (`hyperkit/dictation`). `hyperkit/purchases` and
  `hyperkit/shell` are here.

## Tests

```sh
bundle install
bundle exec rake test
```

The suite reads the cases in [`conformance/`](../conformance/README.md), which
the Elixir package reads too, and `test/turbo_test.rb` needs Chrome (set
`CHROME` to its path if it is not found).
