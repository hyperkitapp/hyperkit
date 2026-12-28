module Hyperkit
  # Whether a request is from the app, and which build of it; and the values
  # a server sends the app in its response headers.
  #
  # The app appends `<Product>/<build>` to its web views' user agent (the
  # protocol's section 2, "Knowing a request is from the app"):
  #
  #   Mozilla/5.0 (iPhone; ...) Mobile/15E148 MyAppShell/14
  #
  # Every method takes a request (anything with `user_agent`), a Rack env, or
  # the user agent string itself.
  #
  # Use it to leave something out of the app's pages, or to give a newer build
  # something an older one draws wrong. Do not use it to decide whether to
  # send declarations: send them always, since a browser ignores them.
  module Shell
    # The values the app reads from `X-Shell-Present` (the protocol's "How a
    # navigation is presented"). It reads no other.
    PRESENTS = %w[sheet popover external].freeze

    PRESENT_HEADER = "x-shell-present".freeze
    MINIMUM_BUILD_HEADER = "x-shell-minimum-build".freeze

    module_function

    # Whether this is the app, by `<product>/` in the user agent.
    def app?(source, product = nil)
      !scan(source, product).nil?
    end

    # The app's build, an integer, or nil when this is not the app (or the
    # build is not a number). A build is compared, never matched exactly:
    # `at_least?`.
    def build(source, product = nil)
      digits = scan(source, product)
      Integer(digits, 10) unless digits.nil? || digits.empty?
    end

    # Whether this is the app, at this build or a later one: for something an
    # older build has not got. False in a browser.
    def at_least?(source, build, product = nil)
      raise ArgumentError, "a build is a whole number, got: #{build.inspect}" unless build.is_a?(Integer)

      this = build(source, product)
      !this.nil? && this >= build
    end

    # The user agent of a request, a Rack env, or a string as it is. nil when
    # there is none.
    def user_agent(source)
      case source
      when String, nil then source
      when Hash then source["HTTP_USER_AGENT"]
      else source.user_agent if source.respond_to?(:user_agent)
      end
    end

    # The value for `X-Shell-Present`: `sheet`, `popover` or `external`. Any
    # other raises, since the app would ignore it.
    def present(value)
      value = value.to_s if value.is_a?(Symbol)
      return value if PRESENTS.include?(value)

      raise ArgumentError, "X-Shell-Present is read only as one of #{PRESENTS.join(", ")}, got: #{value.inspect}"
    end

    # Asks the app to present this page as a sheet, a popover, or outside the
    # app, when the page was reached by a link that said nothing. `headers` is
    # a response's headers.
    def put_present(headers, value)
      headers[PRESENT_HEADER] = present(value)
      headers
    end

    # The value for `X-Shell-Minimum-Build`: a whole number of 0 or more.
    def minimum_build(build)
      return build.to_s if build.is_a?(Integer) && build >= 0

      raise ArgumentError, "a minimum build is a whole number of 0 or more, got: #{build.inspect}"
    end

    # The oldest build of the app this server still serves. An app whose build
    # is below it shows an update card instead of the page; 0 serves every
    # build.
    def put_minimum_build(headers, build)
      headers[MINIMUM_BUILD_HEADER] = minimum_build(build)
      headers
    end

    # The build after `<product>/`, where the product starts the agent or
    # follows a space or bracket: `NotMyAppShell/3` is not `MyAppShell`. The
    # digits (possibly none) when the product is there, else nil.
    def scan(source, product)
      agent = user_agent(source)
      return unless agent.is_a?(String)

      agent[%r{(?:\A|[\s(;])#{Regexp.escape(product || Hyperkit.product)}/(\d*)}, 1]
    end
    private_class_method :scan
  end
end
