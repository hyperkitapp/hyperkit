# The scripts the app puts in every page, read out of the Swift package so a
# browser can run them as the app's web view does. A test that drives them
# sees what the app would be told.
module Bridge
  SOURCES = File.join(Conformance::ROOT, "Sources", "Hyperkit")

  def self.available? = Dir.exist?(SOURCES)

  # ShellScreen.markScript: added as the document starts.
  def self.mark
    raw(File.read(File.join(SOURCES, "ShellScreen.swift")), "public static let markScript = ")
  end

  # ShellBridge.source(queries:): added as the document ends.
  def self.script
    template = cooked(File.read(File.join(SOURCES, "ShellBridge.swift")), "static let template = ")
    look = cooked(File.read(File.join(SOURCES, "ShellLook.swift")), "static let script = local + ")
    look = look.sub('\(wait)') { "300" }
    raise "the bridge's template has changed shape" unless template.include?("__QUERIES__") && template.include?("__LOOK__")

    template.sub("__QUERIES__") { JSON.generate(queries) }.sub("__LOOK__") { look }
  end

  # ShellQuery.defaults, as the JSON the app bakes into the script.
  def self.queries
    swift = File.read(File.join(SOURCES, "ShellConfiguration.swift"))
    block = swift[/public static let defaults: \[String: ShellQuery\] = \[\n(.*?)\n    \]\n/m, 1] or raise "ShellQuery.defaults not found"
    queries = {}
    block.scan(/^        "(\w+)": ShellQuery\(\[\n(.*?)^        \]\),/m) do |key, candidates|
      queries[key] = {"candidates" => candidates.scan(/\.init\((.*)\),?$/).map { |(arguments)| candidate(arguments) }}
    end
    raise "ShellQuery.defaults has changed shape" unless %w[title present sheet].all? { |key| queries[key]&.fetch("candidates")&.any? }

    queries
  end

  def self.candidate(arguments)
    selector = arguments[/\A#"(.*?)"#/, 1] || arguments[/\A"(.*?)"/, 1] or raise "a query's selector: #{arguments}"
    {
      "selector" => selector,
      "attribute" => arguments[/attribute: "([^"]*)"/, 1],
      "computedStyle" => arguments[/computedStyle: "([^"]*)"/, 1],
      "kind" => arguments[/kind: "([^"]*)"/, 1]
    }.compact
  end

  # A raw string (#"""..."""#): as written.
  def self.raw(swift, declaration)
    swift[/#{Regexp.escape(declaration)}#"""\n(.*?)\n\s*"""#/m, 1] or raise "#{declaration} not found"
  end

  # An ordinary multiline string ("""..."""): its escapes undone.
  def self.cooked(swift, declaration)
    text = swift[/#{Regexp.escape(declaration)}"""\n(.*?)\n\s*"""\n/m, 1] or raise "#{declaration} not found"
    text.gsub(/\\(.)/) do
      case $1
      when "\\" then "\\"
      when '"' then '"'
      when "n" then "\n"
      when "(" then '\('
      else raise "an escape this does not know in #{declaration}: \\#{$1}"
      end
    end
  end
end
