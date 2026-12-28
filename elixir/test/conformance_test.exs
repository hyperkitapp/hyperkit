defmodule Hyperkit.ConformanceTest do
  @moduledoc """
  The cases every server package is held to (`conformance/` at the
  repository's root). The Ruby package reads the same files, so a difference
  between the two fails in one of them.
  """
  use ExUnit.Case, async: true
  import Plug.Test
  import Plug.Conn
  import Phoenix.LiveViewTest

  alias Hyperkit.Shell

  @root Path.expand("../../conformance", __DIR__)

  defp read(name), do: @root |> Path.join(name) |> File.read!() |> Jason.decode!()

  # The attributes of the first `name` tag, bare ones as "".
  defp attributes(html, name) do
    [_, attrs] = Regex.run(~r/<#{name}(\s[^>]*)?>/, html)

    ~r/([^\s=<>\/]+)(?:="([^"]*)")?/
    |> Regex.scan(attrs)
    |> Map.new(fn
      [_, key] -> {key, ""}
      [_, key, value] -> {key, value}
    end)
  end

  defp socket, do: %Phoenix.LiveView.Socket{private: %{live_temp: %{}}}

  @components %{
    "tabs" => &Hyperkit.Components.shell_tabs/1,
    "tab" => &Hyperkit.Components.shell_tab/1,
    "header" => &Hyperkit.Components.shell_header/1,
    "title" => &Hyperkit.Components.shell_title/1,
    "subtitle" => &Hyperkit.Components.shell_subtitle/1,
    "mark" => &Hyperkit.Components.shell_mark/1,
    "item" => &Hyperkit.Components.shell_item/1,
    "menu" => &Hyperkit.Components.shell_menu/1,
    "menu_group" => &Hyperkit.Components.shell_menu_group/1,
    "menu_item" => &Hyperkit.Components.shell_menu_item/1,
    "sidebar" => &Hyperkit.Components.shell_sidebar/1,
    "inspector" => &Hyperkit.Components.shell_inspector/1,
    "probe" => &Hyperkit.Components.probe/1
  }

  test "the app is known by its user agent" do
    for %{"agent" => agent, "product" => product, "says" => says} = it <-
          read("shell.json")["agents"] do
      assert Shell.app?(agent, product) == it["app"], says
      assert Shell.build(agent, product) == it["build"], says

      for {build, answer} <- it["at_least"] do
        assert Shell.at_least?(agent, String.to_integer(build), product) == answer,
               "#{says}: at least #{build}"
      end
    end
  end

  test "a presentation is sent as the header the app reads, and only one it reads" do
    %{"header" => header, "sent" => sent, "refused" => refused} = read("shell.json")["present"]

    for value <- sent do
      assert get_resp_header(Shell.put_present(conn(:get, "/"), value), header) == [value]

      assert get_resp_header(Shell.put_present(conn(:get, "/"), String.to_atom(value)), header) ==
               [value]
    end

    for value <- refused ++ [nil] do
      assert_raise ArgumentError, fn -> Shell.put_present(conn(:get, "/"), value) end
    end
  end

  test "the oldest build served is a whole number of 0 or more" do
    %{"header" => header, "sent" => sent, "refused" => refused} =
      read("shell.json")["minimum_build"]

    for build <- sent do
      assert get_resp_header(Shell.put_minimum_build(conn(:get, "/"), build), header) ==
               [Integer.to_string(build)]
    end

    for build <- refused ++ [nil] do
      assert_raise ArgumentError, fn -> Shell.put_minimum_build(conn(:get, "/"), build) end
    end
  end

  test "a finished page closes to a path of this site" do
    %{"taken" => taken, "refused" => refused} = read("shell.json")["close"]

    for to <- taken do
      assert [["shell-close", %{to: ^to}]] =
               Shell.close(socket(), to).private.live_temp[:push_events]
    end

    for to <- refused ++ [nil] do
      assert_raise ArgumentError, fn -> Shell.close(socket(), to) end
    end
  end

  test "only an https address is opened outside" do
    %{"taken" => taken, "refused" => refused} = read("shell.json")["open_outside"]

    for url <- taken do
      assert [["shell-open", %{url: ^url}]] =
               Shell.open_outside(socket(), url).private.live_temp[:push_events]
    end

    for url <- refused ++ [nil] do
      assert_raise FunctionClauseError, fn -> Shell.open_outside(socket(), url) end
    end
  end

  test "every declaration writes the attributes the protocol names" do
    for %{"component" => component, "with" => with, "tag" => tag, "says" => says} = it <-
          read("markup.json") do
      assigns =
        with
        |> Map.new(fn {key, value} -> {String.to_atom(key), value} end)
        |> Map.put(:inner_block, [%{inner_block: fn _, _ -> "" end}])

      html = render_component(Map.fetch!(@components, component), assigns)
      assert attributes(html, tag) == it["attributes"], says
    end
  end

  test "the probe answers as every package does" do
    probe = read("probe.json")

    path =
      Path.join(
        System.tmp_dir!(),
        "hyperkit-conformance-#{System.unique_integer([:positive])}.jsonl"
      )

    on_exit(fn -> File.rm(path) end)
    opts = Hyperkit.Probe.Plug.init(store: {Hyperkit.Probe.FileStore, path: path})

    for %{"method" => method, "body" => body, "status" => status, "says" => says} <-
          probe["answers"] do
      conn = conn(method |> String.downcase() |> String.to_atom(), "/", body)
      assert Hyperkit.Probe.Plug.call(conn, opts).status == status, says
    end

    assert Hyperkit.Probe.page(probe["report"]) == probe["page"]
  end
end
