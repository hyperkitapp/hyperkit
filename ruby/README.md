# Hyperkit for Rails

The server's side of [Hyperkit](../README.md), for Rails apps and any Rack app,
and the adapter that lets the app follow [Turbo](https://turbo.hotwired.dev).

Hyperkit's protocol is attributes, meta tags and headers, and a server needs no
library to speak it. This gem holds the few things a server does with code
rather than markup:

- `hyperkit/turbo`: the JavaScript that tells the app when Turbo has changed
  the page. This is the one part a Turbo app cannot do without.
- `Hyperkit::Shell`: whether a request is from the app, and which build of it.
- `Hyperkit::Helpers` and `Hyperkit::Attributes`: the tabs, the page's header,
  the title's menu, the sidebar and inspector panes and the probe's meta tags,
  as view helpers and as hashes of attributes (for Phlex, ViewComponent or
  anything else that writes tags).
- `Hyperkit::Controller`: the response's headers and the page's presentation.
- `Hyperkit::Probe`: taking and keeping the reports the app's performance probe
  sends.

**What has been run.** The app's own page scripts, Turbo 8 and `hyperkit/turbo`
are run together in a browser on every change (`test/turbo_test.rb`): a visit,
a form that comes back with errors, a redirect, back, a link that names a
method, and the links the app takes for itself. It has not yet been walked in
an app on a device. The same holds for everything below that is not markup.

## Install

```ruby
# Gemfile
gem "hyperkit-rails", github: "hyperkitapp/hyperkit", glob: "ruby/*.gemspec"
```

The gem lives in the `ruby/` folder of the Swift package's repository and takes
its version from the same release tag; add `tag:` once a release has it. It has no dependencies of its own. In a
Rails app it adds its helpers to every view and `Hyperkit::Controller` to every
controller; in a plain Rack app, `require "hyperkit"` and call the modules.

## Turbo

```js
// app/javascript/application.js
import "@hotwired/turbo-rails"
import "hyperkit/turbo-rails"
```

With importmap-rails the names are pinned for you. With a bundler, or Turbo
without Rails, take the one file (`app/assets/javascripts/hyperkit/turbo.js`,
no dependencies) and start it yourself:

```js
import {start} from "./hyperkit/turbo"
start()          // or start({cable}) with Turbo's cable
```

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
