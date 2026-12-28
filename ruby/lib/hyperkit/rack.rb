require "hyperkit"

# Hyperkit for any Rack app (Sinatra, Roda, Hanami, a `config.ru`): nothing
# here needs Rails, or Rack's own gem.
#
#   use Hyperkit::Middleware, minimum_build: 12
#   map("/hyperkit") { run Hyperkit::Assets.new }
#   map("/probe") { run Hyperkit::Probe::App.new(store: ...) }
require "hyperkit/middleware"
require "hyperkit/assets"
require "hyperkit/probe"
