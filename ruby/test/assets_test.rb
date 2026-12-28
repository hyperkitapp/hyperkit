require "test_helper"

# The page's half that every server package ships is one file, kept twice:
# here and in the Elixir package. They may not differ.
class AssetsTest < Minitest::Test
  GEM = File.expand_path("../app/assets", __dir__)
  ELIXIR = File.join(Conformance::ROOT, "elixir", "priv", "static")

  SHARED = {
    "javascripts/hyperkit/shell.js" => "shell.js",
    "javascripts/hyperkit/purchases.js" => "purchases.js",
    "stylesheets/hyperkit/shell.css" => "shell.css"
  }.freeze

  def test_the_shared_files_are_the_elixir_packages
    skip "the Elixir package is in the Hyperkit repository, not in the gem" unless Dir.exist?(ELIXIR)

    SHARED.each do |ours, theirs|
      assert_equal File.read(File.join(ELIXIR, theirs)), File.read(File.join(GEM, ours)),
        "#{ours} differs from elixir/priv/static/#{theirs}: copy the changed one over the other"
    end
  end

  def test_every_pin_has_its_file
    pins = File.read(File.expand_path("../config/importmap.rb", __dir__)).scan(/to: "([^"]+)"/).flatten
    assert_equal 6, pins.size
    pins.each { |file| assert File.exist?(File.join(GEM, "javascripts", file)), file }
  end

  # Each script names the others as `hyperkit/<name>`: every name it imports
  # is pinned, so importmap-rails and Hyperkit::Assets.importmap both find it.
  def test_every_import_is_pinned
    pinned = File.read(File.expand_path("../config/importmap.rb", __dir__)).scan(/pin "([^"]+)"/).flatten
    Dir[File.join(GEM, "javascripts/hyperkit/*.js")].each do |file|
      File.read(file).scan(/^import .* from "(hyperkit\/[^"]+)"/).flatten.each do |name|
        assert_includes pinned, name, "#{File.basename(file)} imports #{name}"
      end
    end
  end

  def test_one_version_for_every_package
    mix = File.join(Conformance::ROOT, "elixir", "mix.exs")
    skip "the Elixir package is in the Hyperkit repository, not in the gem" unless File.exist?(mix)

    assert_equal File.read(mix)[/@version "([^"]+)"/, 1], Hyperkit::VERSION
  end
end
