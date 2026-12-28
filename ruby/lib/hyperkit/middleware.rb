module Hyperkit
  # Says who is asking, once, for everything after it:
  #
  #   use Hyperkit::Middleware
  #
  #   env["hyperkit.client"].app?
  #
  # and, given `minimum_build:`, tells the app the oldest build this server
  # still serves, on every response. An app below it shows an update card
  # instead of the page.
  class Middleware
    CLIENT = "hyperkit.client".freeze

    def initialize(app, minimum_build: nil, product: nil)
      @app = app
      @minimum_build = Shell.minimum_build(minimum_build) unless minimum_build.nil?
      @product = product
    end

    def call(env)
      env[CLIENT] ||= Client.of(env, @product)
      status, headers, body = @app.call(env)
      headers[Shell::MINIMUM_BUILD_HEADER] ||= @minimum_build if @minimum_build
      [status, headers, body]
    end
  end
end
