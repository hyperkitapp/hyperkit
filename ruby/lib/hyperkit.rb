require "hyperkit/version"

# The server's side of Hyperkit, for Ruby.
#
# Hyperkit wraps a server-rendered web app as a native iPhone, iPad and Mac
# app. Its protocol is attributes, meta tags and headers, and a server needs
# no library to speak it. This gem holds the few things a server does with
# code rather than markup, in layers. Each is one `require`, and needs only
# the ones above it:
#
#   require "hyperkit"         Ruby alone: who is asking, and the protocol's
#                              declarations as hashes of attributes
#                              (Hyperkit::Shell, ::Client, ::Attributes)
#   require "hyperkit/rack"    any Rack app: the client in the env, the
#                              gem's JavaScript and CSS, the probe's endpoint
#                              (Hyperkit::Middleware, ::Assets, ::Probe)
#   require "hyperkit/rails"   Rails: view helpers, a controller's words, the
#                              asset pipeline and importmap
#                              (Hyperkit::Helpers, ::Controller, ::Engine)
#   require "hyperkit/turbo"   Turbo: what a server says to an open page
#                              (Hyperkit::Streams), beside the JavaScript
#                              adapter `hyperkit/turbo`
#
# `gem "hyperkit-ruby"` in a Gemfile loads what the app has: Rack always,
# Rails where Rails is.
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
require "hyperkit/client"
require "hyperkit/attributes"
