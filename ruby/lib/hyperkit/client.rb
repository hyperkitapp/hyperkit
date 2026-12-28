module Hyperkit
  # Who is asking: the app, or a browser. Made from a request, a Rack env or
  # a user agent, and asked the same things anywhere: a Rack handler, a Rails
  # controller, a view.
  #
  #   client = Hyperkit::Client.of(env)
  #   client.app?            # false in a browser
  #   client.build           # 14, or nil
  #   client.at_least?(14)   # for something an older build has not got
  Client = Data.define(:user_agent, :product) do
    # `source` is a request (anything with `user_agent`), a Rack env, or the
    # user agent itself.
    def self.of(source, product = nil)
      new(user_agent: Shell.user_agent(source), product: product)
    end

    def app? = Shell.app?(user_agent, product)
    def build = Shell.build(user_agent, product)
    def at_least?(build) = Shell.at_least?(user_agent, build, product)
  end
end
