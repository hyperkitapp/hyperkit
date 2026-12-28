require "hyperkit/rack"

# Hyperkit for Rails: the helpers in every view, a controller's words in
# every controller, and the JavaScript and CSS where the asset pipeline and
# importmap-rails find them. Built on the Rack layer, which a Rails app can
# use as it is (`config.middleware.use Hyperkit::Middleware, minimum_build: 12`).
require "hyperkit/helpers"
require "hyperkit/controller"
require "hyperkit/engine"
