defmodule Hyperkit.LiveViewTest do
  @moduledoc """
  The app's own scripts, LiveView's runtime and `hyperkit/shell` in one page,
  in a browser: what the app is told as a person moves through a site that
  LiveView drives. Chrome is not WebKit, so this is not the app; it is the
  three scripts together, which nothing else here runs. A change to the
  bridge that LiveView cannot follow fails here.
  """
  use ExUnit.Case, async: false

  alias Hyperkit.Test.{Bridge, Site}

  @chrome [
            System.get_env("CHROME"),
            "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome"
            | Enum.map(
                ~w[google-chrome google-chrome-stable chromium chromium-browser],
                &System.find_executable/1
              )
          ]
          |> Enum.find(&(&1 && File.exists?(&1)))

  # Where the walk cannot run, its tests are skipped: the package from Hex has
  # no Swift sources, and a machine may have no Chrome. CI asks for a failure.
  cond do
    not Bridge.available?() ->
      @moduletag skip: "the app's scripts are in the Hyperkit repository, not in the package"

    is_nil(@chrome) and is_nil(System.get_env("HYPERKIT_REQUIRE_BROWSER")) ->
      @moduletag skip: "no Chrome to run the walk in (set CHROME to one)"

    true ->
      :ok
  end

  setup_all do
    if is_nil(@chrome), do: raise("no Chrome to run the walk in")
    %{walk: walk()}
  end

  setup %{walk: walk} do
    if error = walk["error"], do: flunk(error)
    :ok
  end

  defp walk do
    # What the app's web view has that a browser has not: somewhere to post to.
    app = """
    window.__told = [];
    window.webkit = {messageHandlers: {shell: {postMessage: function (m) { window.__told.push(m); }}}};
    """

    url =
      Site.start(%{
        "/app.js" => app <> Bridge.mark(),
        "/bridge.js" => Bridge.script(),
        "/driver.js" => File.read!(Path.expand("support/driver.js", __DIR__))
      })

    profile = Path.join(System.tmp_dir!(), "hyperkit-walk-#{System.unique_integer([:positive])}")

    chrome =
      Port.open({:spawn_executable, @chrome}, [
        :binary,
        :stderr_to_stdout,
        args:
          ~w[--headless=new --disable-gpu --no-sandbox --no-first-run --user-data-dir=#{profile} #{url}]
      ])

    try do
      receive do
        {:walked, result} -> result
      after
        60_000 -> %{"error" => "the browser sent nothing back in a minute"}
      end
    after
      with {:os_pid, pid} <- Port.info(chrome, :os_pid),
           do: System.cmd("kill", [to_string(pid)], stderr_to_stdout: true)

      File.rm_rf(profile)
    end
  end

  @home %{
    "path" => "/",
    "present" => nil,
    "title" => "Inbox",
    "tabs" => ~w[inbox settings],
    "header" => "Inbox"
  }

  defp page(step), do: Map.take(step, ~w[path present title tabs header])
  defp asked(step), do: Enum.map(step["asked"], &Map.take(&1, ~w[present path]))

  test "the page as served is read as any page is", %{walk: walk} do
    assert walk["first"] == @home
    assert "shell-toolbar" in walk["classes"]
  end

  test "a link that says how it opens is the app's, and LiveView leaves it", %{walk: walk} do
    assert asked(walk["sheetLink"]) == [%{"present" => "sheet", "path" => "/flow/1"}]
    assert walk["sheetLink"]["stayed"], "LiveView followed a link the app took"
  end

  test "a deeper link with no word is pushed, and LiveView leaves it", %{walk: walk} do
    assert asked(walk["deeperLink"]) == [%{"present" => "push", "path" => "/threads/7"}]
    assert walk["deeperLink"]["stayed"]
  end

  test "a patch stays in the page and is never a new screen", %{walk: walk} do
    patch = walk["patch"]
    assert page(patch) == %{@home | "path" => "/?filter=unread"}
    assert patch["filter"] == "unread", "the server did not hear the patch"
    assert patch["patch"]
    assert patch["asked"] == 0
    assert patch["loading"] == ~w[start:patch stop]
  end

  test "a page LiveView puts in place says its own presentation", %{walk: walk} do
    in_place = walk["inPlace"]

    assert page(in_place) == %{
             "path" => "/flow/1",
             "present" => "sheet",
             "title" => "Step 1",
             "tabs" => [],
             "header" => nil
           }

    refute in_place["patch"]
    assert in_place["asked"] == 0
    assert List.first(in_place["loading"]) == "start:redirect"
    assert List.last(in_place["loading"]) == "stop"
  end

  # LiveView's page-loading events miss a popstate; the bridge reads on phx:navigate.
  test "the way back is read, though LiveView says less about it", %{walk: walk} do
    back = walk["back"]
    assert page(back) == %{@home | "path" => "/?filter=unread"}
    assert back["filter"] == "unread"
    assert back["pop"]
    assert back["asked"] == 0
  end

  test "the app takes a page somewhere in place through LiveView", %{walk: walk} do
    assert page(walk["go"]) == %{
             "path" => "/threads/7",
             "present" => nil,
             "title" => "Thread",
             "tabs" => [],
             "header" => nil
           }

    assert page(walk["home"]) == @home
    assert walk["go"]["asked"] == 0
  end

  test "the socket carries a click to the server and its answer back", %{walk: walk} do
    assert walk["event"] == "1"
  end

  test "the server closes a page and opens an address outside", %{walk: walk} do
    assert asked(walk["close"]) == [%{"present" => "dismiss", "path" => "/"}]
    assert walk["close"]["stayed"]

    assert Enum.map(walk["outside"]["asked"], &Map.take(&1, ~w[present href])) == [
             %{"present" => "external", "href" => "https://example.org/docs"}
           ]
  end

  test "the server names an action for the app", %{walk: walk} do
    assert walk["action"] == ["refresh"]
  end

  test "a covered screen lets go of its socket and takes it back", %{walk: walk} do
    refute walk["covered"]["connected"]
    assert walk["covered"]["loading"] == ["start:error"]
    # Connected again, the page is where it was and the server answers.
    assert walk["uncovered"] == %{"path" => "/", "count" => "1", "tabs" => ~w[inbox settings]}
  end
end
