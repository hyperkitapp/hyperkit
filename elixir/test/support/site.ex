defmodule Hyperkit.Test.Site do
  @moduledoc """
  A small site that LiveView drives, served for one test: a home page with
  tabs, a thread beside it, and a flow shown in a sheet. The browser that
  walks it posts what the app was told to `/__result`.
  """

  @session [store: :cookie, key: "_site", signing_salt: "walked-by-a-test"]
  def session, do: @session

  @doc "Starts the site with the scripts to serve. Returns its address."
  def start(scripts) do
    :persistent_term.put(__MODULE__, %{scripts: scripts, test: self()})

    Application.put_env(:hyperkit, Hyperkit.Test.Site.Endpoint,
      adapter: Bandit.PhoenixAdapter,
      http: [ip: {127, 0, 0, 1}, port: 0],
      server: true,
      secret_key_base: String.duplicate("walked-by-a-test", 4),
      live_view: [signing_salt: "walked-by-a-test"],
      pubsub_server: Hyperkit.Test.Site.PubSub,
      check_origin: false
    )

    {:ok, _} =
      Supervisor.start_link(
        [{Phoenix.PubSub, name: Hyperkit.Test.Site.PubSub}, Hyperkit.Test.Site.Endpoint],
        strategy: :one_for_one
      )

    {:ok, {_, port}} = Hyperkit.Test.Site.Endpoint.server_info(:http)
    "http://127.0.0.1:#{port}/"
  end

  def scripts, do: :persistent_term.get(__MODULE__).scripts
  def test, do: :persistent_term.get(__MODULE__).test
end

defmodule Hyperkit.Test.Site.Scripts do
  @moduledoc false
  # The scripts a page loads, and where the walk's result goes.
  import Plug.Conn

  def init(opts), do: opts

  def call(%Plug.Conn{method: "POST", path_info: ["__result"]} = conn, _) do
    {:ok, body, conn} = read_body(conn, length: 1_000_000)
    send(Hyperkit.Test.Site.test(), {:walked, Jason.decode!(body)})
    conn |> send_resp(204, "") |> halt()
  end

  def call(%Plug.Conn{path_info: ["favicon.ico"]} = conn, _),
    do: conn |> send_resp(204, "") |> halt()

  def call(%Plug.Conn{method: "GET", request_path: path} = conn, _) do
    case script(path) do
      nil ->
        conn

      body ->
        conn
        |> put_resp_content_type("text/javascript")
        |> put_resp_header("cache-control", "no-store")
        |> send_resp(200, body)
        |> halt()
    end
  end

  def call(conn, _), do: conn

  defp script("/phoenix.js"),
    do: File.read!(Application.app_dir(:phoenix, "priv/static/phoenix.mjs"))

  defp script("/live_view.js"),
    do:
      File.read!(Application.app_dir(:phoenix_live_view, "priv/static/phoenix_live_view.esm.js"))

  defp script("/hyperkit/" <> file),
    do: File.read!(Path.join(Application.app_dir(:hyperkit, "priv/static"), Path.basename(file)))

  defp script(path), do: Hyperkit.Test.Site.scripts()[path]
end

defmodule Hyperkit.Test.Site.Layouts do
  @moduledoc false
  use Phoenix.Component

  # Every page has the app's own scripts in it, where the app adds them: one
  # as the document starts, the bridge as it ends.
  def root(assigns) do
    ~H"""
    <!DOCTYPE html>
    <html>
      <head>
        <meta charset="utf-8" />
        <meta name="csrf-token" content={Plug.CSRFProtection.get_csrf_token()} />
        <.live_title>{assigns[:page_title]}</.live_title>
        <script src="/app.js">
        </script>
        <script type="importmap">
          {"imports": {"phoenix": "/phoenix.js", "phoenix_live_view": "/live_view.js", "hyperkit/shell": "/hyperkit/shell.js"}}
        </script>
        <script type="module" src="/driver.js">
        </script>
        <script src="/bridge.js" defer>
        </script>
      </head>
      <body>{@inner_content}</body>
    </html>
    """
  end
end

defmodule Hyperkit.Test.Site.Inbox do
  @moduledoc false
  use Phoenix.LiveView
  import Hyperkit.Components

  def mount(_params, _session, socket),
    do: {:ok, assign(socket, page_title: "Inbox", count: 0, filter: "all")}

  def handle_params(params, _uri, socket),
    do: {:noreply, assign(socket, filter: params["filter"] || "all")}

  def handle_event("bump", _, socket), do: {:noreply, update(socket, :count, &(&1 + 1))}
  def handle_event("close", _, socket), do: {:noreply, Hyperkit.Shell.close(socket, "/")}

  def handle_event("outside", _, socket),
    do: {:noreply, Hyperkit.Shell.open_outside(socket, "https://example.org/docs")}

  def handle_event("action", _, socket),
    do: {:noreply, push_event(socket, "shell-action", %{name: "refresh"})}

  def render(assigns) do
    ~H"""
    <.shell_tabs>
      <.shell_tab id="inbox" icon="bubble" navigate="/" current>Inbox</.shell_tab>
      <.shell_tab id="settings" icon="gear" navigate="/settings">Settings</.shell_tab>
    </.shell_tabs>
    <.shell_header>
      <.shell_title>Inbox</.shell_title>
    </.shell_header>
    <.link id="sheet" navigate="/flow/1" data-shell="sheet">New, in a sheet</.link>
    <.link id="flow" navigate="/flow/1" data-shell="inline">New, in place</.link>
    <.link id="deeper" navigate="/threads/7">Thread 7</.link>
    <.link id="unread" patch="/?filter=unread">Unread</.link>
    <p id="filter">{@filter}</p>
    <button id="bump" phx-click="bump">Bump</button>
    <p id="count">{@count}</p>
    <button id="close" phx-click="close">Close</button>
    <button id="outside" phx-click="outside">Docs</button>
    <button id="action" phx-click="action">Refresh</button>
    """
  end
end

defmodule Hyperkit.Test.Site.Thread do
  @moduledoc false
  use Phoenix.LiveView

  def mount(%{"id" => id}, _session, socket),
    do: {:ok, assign(socket, page_title: "Thread", id: id)}

  def render(assigns) do
    ~H"""
    <h1>Thread {@id}</h1>
    """
  end
end

defmodule Hyperkit.Test.Site.Flow do
  @moduledoc false
  use Phoenix.LiveView

  def mount(%{"step" => step}, _session, socket),
    do: {:ok, assign(socket, page_title: "Step #{step}", step: step)}

  # A page LiveView puts in place arrived without an HTTP response, so it says
  # how it is presented in the page.
  def render(assigns) do
    ~H"""
    <main data-shell-present="sheet">
      <h1>Step {@step}</h1>
    </main>
    """
  end
end

defmodule Hyperkit.Test.Site.Router do
  @moduledoc false
  use Phoenix.Router
  import Phoenix.LiveView.Router

  pipeline :browser do
    plug :accepts, ["html"]
    plug :fetch_session
    plug :put_root_layout, html: {Hyperkit.Test.Site.Layouts, :root}
    plug :protect_from_forgery
  end

  scope "/", Hyperkit.Test.Site do
    pipe_through :browser

    live "/", Inbox
    live "/threads/:id", Thread
    live "/flow/:step", Flow
  end
end

defmodule Hyperkit.Test.Site.Endpoint do
  @moduledoc false
  use Phoenix.Endpoint, otp_app: :hyperkit

  socket "/live", Phoenix.LiveView.Socket,
    websocket: [connect_info: [session: Hyperkit.Test.Site.session()]]

  plug Hyperkit.Test.Site.Scripts
  plug Plug.Session, Hyperkit.Test.Site.session()
  plug Hyperkit.Test.Site.Router
end
