# The Swift sources and Turbo are read as text, whatever the machine's locale.
Encoding.default_external = Encoding::UTF_8

$LOAD_PATH.unshift File.expand_path("../lib", __dir__)

require "json"
require "action_view"
require "hyperkit/rack"
require "hyperkit/turbo"
require "hyperkit/helpers"
require "hyperkit/controller"
require "minitest/autorun"

module Conformance
  ROOT = File.expand_path("../..", __dir__)

  # What every server package says (conformance/ at the repository's root),
  # or nil where the gem stands alone, away from the repository.
  def self.read(name)
    path = File.join(ROOT, "conformance", name)
    JSON.parse(File.read(path)) if File.exist?(path)
  end
end
