module Hyperkit
  # The gem's JavaScript and CSS, for an app with no asset pipeline of its
  # own to find them: a Rack app, mounted where the pages ask for them.
  #
  #   map("/hyperkit") { run Hyperkit::Assets.new }
  #
  #   <link rel="stylesheet" href="/hyperkit/shell.css">
  #   <script type="importmap">{"imports": {
  #     "hyperkit/shell": "/hyperkit/shell.js",
  #     "hyperkit/navigation": "/hyperkit/navigation.js",
  #     "hyperkit/turbo": "/hyperkit/turbo.js"
  #   }}</script>
  #
  # The scripts name each other as `hyperkit/<name>`, so a page that loads
  # them as modules names them that way too (`Assets.importmap` writes it).
  # A Rails app needs none of this: the engine hands the same files to the
  # asset pipeline and importmap-rails.
  class Assets
    ROOT = File.expand_path("../../app/assets", __dir__)
    DIRECTORIES = {".js" => "javascripts/hyperkit", ".css" => "stylesheets/hyperkit"}.freeze
    TYPES = {".js" => "text/javascript; charset=utf-8", ".css" => "text/css; charset=utf-8"}.freeze

    # The files, by the name a page asks for: "turbo.js" => its path.
    FILES = DIRECTORIES.flat_map { |extension, directory|
      Dir[File.join(ROOT, directory, "*#{extension}")].map { |path| [File.basename(path), path] }
    }.to_h.freeze

    # The import map's `imports` for the scripts, served under `prefix`.
    def self.importmap(prefix = "/hyperkit")
      FILES.keys.grep(/\.js\z/).sort.to_h { |name| ["hyperkit/#{name.delete_suffix(".js")}", "#{prefix}/#{name}"] }
    end

    def initialize(max_age: 3600)
      @cache = "public, max-age=#{Integer(max_age)}"
    end

    def call(env)
      return [405, {"allow" => "GET, HEAD"}, []] unless %w[GET HEAD].include?(env["REQUEST_METHOD"])

      name = env["PATH_INFO"].to_s.delete_prefix("/")
      path = FILES[name] or return [404, {"content-type" => "text/plain"}, ["Not found"]]
      body = File.binread(path)
      headers = {"content-type" => TYPES.fetch(File.extname(name)), "content-length" => body.bytesize.to_s, "cache-control" => @cache}
      [200, headers, env["REQUEST_METHOD"] == "HEAD" ? [] : [body]]
    end
  end
end
