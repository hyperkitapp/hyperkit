require_relative "lib/hyperkit/version"

Gem::Specification.new do |spec|
  spec.name = "hyperkit-rails"
  spec.version = Hyperkit::VERSION
  spec.authors = ["Hyperkit"]
  spec.summary = "Server-side helpers for Rails and Rack apps that Hyperkit wraps as native apps."
  spec.description = "Hyperkit wraps a server-rendered web app as a native iPhone, iPad and Mac app. " \
    "This is the server's side for Ruby: whether a request is from the app, the protocol's markup as helpers, " \
    "its headers, the performance probe's endpoint, and the adapter that lets the app follow Turbo."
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
