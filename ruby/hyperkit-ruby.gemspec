require_relative "lib/hyperkit/version"

Gem::Specification.new do |spec|
  spec.name = "hyperkit-ruby"
  spec.version = Hyperkit::VERSION
  spec.authors = ["Hyperkit"]
  spec.summary = "The server's side of Hyperkit for Ruby, in layers: plain Ruby, Rack, Rails and Turbo."
  spec.description = "Hyperkit wraps a server-rendered web app as a native iPhone, iPad and Mac app. " \
    "This is the server's side for Ruby, in layers that each need only the ones beneath: plain Ruby (who is asking, " \
    "the protocol's markup as attributes), Rack (middleware, the assets, the performance probe's endpoint), " \
    "Rails (view helpers, controllers, importmap) and Turbo (the adapter that lets the app follow it)."
  spec.homepage = "https://github.com/hyperkitapp/hyperkit"
  spec.license = "MIT"
  spec.required_ruby_version = ">= 3.2"
  spec.metadata = {
    "source_code_uri" => "https://github.com/hyperkitapp/hyperkit/tree/main/ruby",
    "changelog_uri" => "https://github.com/hyperkitapp/hyperkit/blob/main/CHANGELOG.md"
  }
  spec.files = Dir["lib/**/*.rb", "app/**/*", "config/**/*", "README.md"]
  spec.require_paths = ["lib"]

  spec.add_development_dependency "actionview", ">= 7.1"
  spec.add_development_dependency "minitest", ">= 5.0"
  spec.add_development_dependency "rake", ">= 13.0"
  spec.add_development_dependency "turbo-rails", ">= 2.0"
  spec.add_development_dependency "webrick", ">= 1.8"
end
