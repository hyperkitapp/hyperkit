require "hyperkit/version"

# The server's side of Hyperkit, for Rails apps (and any Rack app).
#
# Hyperkit wraps a server-rendered web app as a native iPhone, iPad and Mac
# app. Its protocol is attributes, meta tags and headers, and a server needs
# no library to speak it. This gem holds the few things a server does with
# code rather than markup:
#
# * Hyperkit::Shell: whether a request is from the app, and which build of it.
# * Hyperkit::Attributes and Hyperkit::Helpers: the protocol's declarations,
#   as hashes of attributes and as view helpers.
# * Hyperkit::Controller: the response's headers and the page's presentation.
# * Hyperkit::Probe: receiving and keeping the reports the app's performance
#   probe sends.
# * `hyperkit/turbo`: the JavaScript that lets the app follow Turbo.
#
# The protocol is docs/protocol.md in the Hyperkit repository.
module Hyperkit
  class << self
    # What the app adds to its user agent (`configuration.userAgentProduct`
    # in Swift). Name it once:
    #
    #   Hyperkit.product = "MyAppShell"
    #
    # With none, it is "Hyperkit", the Swift package's default.
    attr_writer :product

    def product = @product || "Hyperkit"
  end
end

require "hyperkit/shell"
require "hyperkit/attributes"
require "hyperkit/streams"
require "hyperkit/probe"
require "hyperkit/helpers"
require "hyperkit/controller"
require "hyperkit/engine" if defined?(Rails::Engine)
