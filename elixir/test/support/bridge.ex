defmodule Hyperkit.Test.Bridge do
  @moduledoc """
  The scripts the app puts in every page, read out of the Swift package so a
  browser can run them as the app's web view does. A test that drives them
  sees what the app would be told. `ruby/test/support/bridge.rb` reads them
  the same way for the Ruby package.
  """

  @sources Path.expand("../../../Sources/Hyperkit", __DIR__)

  def available?, do: File.dir?(@sources)

  @doc "ShellScreen.markScript: added as the document starts."
  def mark do
    raw(read("ShellScreen.swift"), "public static let markScript = ")
  end

  @doc "ShellBridge.source(queries:): added as the document ends."
  def script do
    template = cooked(read("ShellBridge.swift"), "static let template = ")

    look =
      read("ShellLook.swift")
      |> cooked("static let script = local + ")
      |> String.replace("\\(wait)", "300")

    unless template =~ "__QUERIES__" and template =~ "__LOOK__",
      do: raise("the bridge's template has changed shape")

    template
    |> String.replace("__QUERIES__", fn _ -> Jason.encode!(queries()) end)
    |> String.replace("__LOOK__", fn _ -> look end)
  end

  @doc "ShellQuery.defaults, as the JSON the app bakes into the script."
  def queries do
    swift = read("ShellConfiguration.swift")

    [_, block] =
      Regex.run(
        ~r/public static let defaults: \[String: ShellQuery\] = \[\n(.*?)\n    \]\n/s,
        swift
      ) ||
        raise "ShellQuery.defaults not found"

    queries =
      for [_, key, candidates] <-
            Regex.scan(~r/^        "(\w+)": ShellQuery\(\[\n(.*?)^        \]\),/ms, block),
          into: %{} do
        {key,
         %{
           "candidates" =>
             for(
               [_, arguments] <- Regex.scan(~r/\.init\((.*)\),?$/m, candidates),
               do: candidate(arguments)
             )
         }}
      end

    unless Enum.all?(~w[title present sheet], &match?(%{"candidates" => [_ | _]}, queries[&1])),
      do: raise("ShellQuery.defaults has changed shape")

    queries
  end

  defp candidate(arguments) do
    selector =
      capture(~r/\A#"(.*?)"#/, arguments) || capture(~r/\A"(.*?)"/, arguments) ||
        raise "a query's selector: #{arguments}"

    %{
      "selector" => selector,
      "attribute" => capture(~r/attribute: "([^"]*)"/, arguments),
      "computedStyle" => capture(~r/computedStyle: "([^"]*)"/, arguments),
      "kind" => capture(~r/kind: "([^"]*)"/, arguments)
    }
    |> Map.reject(fn {_, value} -> is_nil(value) end)
  end

  defp capture(pattern, text) do
    case Regex.run(pattern, text) do
      [_, found] -> found
      _ -> nil
    end
  end

  defp read(file), do: File.read!(Path.join(@sources, file))

  # A raw string (#"""..."""#): as written.
  defp raw(swift, declaration) do
    capture(~r/#{Regex.escape(declaration)}#"""\n(.*?)\n\s*"""#/s, swift) ||
      raise "#{declaration} not found"
  end

  # An ordinary multiline string ("""..."""): its escapes undone.
  defp cooked(swift, declaration) do
    text =
      capture(~r/#{Regex.escape(declaration)}"""\n(.*?)\n\s*"""\n/s, swift) ||
        raise "#{declaration} not found"

    Regex.replace(~r/\\(.)/s, text, fn _, escaped ->
      case escaped do
        "\\" -> "\\"
        "\"" -> "\""
        "n" -> "\n"
        "(" -> "\\("
        other -> raise "an escape this does not know in #{declaration}: \\#{other}"
      end
    end)
  end
end
