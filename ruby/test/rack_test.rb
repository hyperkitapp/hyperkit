require "test_helper"

# The Rack layer: who is asking, in the env; the oldest build served, on
# every response; and the gem's scripts and styles for an app with no asset
# pipeline.
class RackTest < Minitest::Test
  APP_AGENT = "Mozilla/5.0 (iPhone; CPU iPhone OS 26_0 like Mac OS X) Mobile/15E148 MyAppShell/14".freeze
  BROWSER_AGENT = "Mozilla/5.0 (Macintosh; Intel Mac OS X 10_15_7) Version/26.0 Safari/605.1.15".freeze

  def setup
    @product = Hyperkit.product
    Hyperkit.product = "MyAppShell"
  end

  def teardown
    Hyperkit.product = @product
  end

  def through(agent, **options)
    seen = nil
    inner = ->(env) { seen = env; [200, {"content-type" => "text/plain"}, ["ok"]] }
    response = Hyperkit::Middleware.new(inner, **options).call("HTTP_USER_AGENT" => agent)
    [seen["hyperkit.client"], response]
  end

  def test_the_client_is_the_app
    client, = through(APP_AGENT)
    assert client.app?
    assert_equal 14, client.build
    assert client.at_least?(14)
    refute client.at_least?(15)
  end

  def test_the_client_is_a_browser
    client, = through(BROWSER_AGENT)
    refute client.app?
    assert_nil client.build
    refute client.at_least?(0)
  end

  def test_a_client_of_a_request_or_an_agent
    request = Struct.new(:user_agent).new(APP_AGENT)
    assert Hyperkit::Client.of(request).app?
    assert Hyperkit::Client.of(APP_AGENT).app?
    refute Hyperkit::Client.of(nil).app?
    refute Hyperkit::Client.of(APP_AGENT, "OtherShell").app?
  end

  def test_the_minimum_build_is_on_every_response
    _, (_, headers) = through(BROWSER_AGENT, minimum_build: 12)
    assert_equal "12", headers["x-shell-minimum-build"]
  end

  def test_no_minimum_build_unless_asked
    _, (_, headers) = through(APP_AGENT)
    refute headers.key?("x-shell-minimum-build")
  end

  def test_a_response_that_said_its_own_minimum_keeps_it
    inner = ->(_env) { [200, {"x-shell-minimum-build" => "20"}, []] }
    _, headers, = Hyperkit::Middleware.new(inner, minimum_build: 12).call({})
    assert_equal "20", headers["x-shell-minimum-build"]
  end

  def test_a_minimum_build_that_is_not_a_build_is_refused
    assert_raises(ArgumentError) { Hyperkit::Middleware.new(->(_) {}, minimum_build: "12") }
  end

  def get(path, method = "GET")
    Hyperkit::Assets.new.call("REQUEST_METHOD" => method, "PATH_INFO" => path)
  end

  def test_assets_serves_a_script
    status, headers, body = get("/turbo.js")
    assert_equal 200, status
    assert_equal "text/javascript; charset=utf-8", headers["content-type"]
    assert_includes body.join, "hyperkit/navigation"
    assert_equal body.join.bytesize.to_s, headers["content-length"]
  end

  def test_assets_serves_the_stylesheet
    status, headers, = get("/shell.css")
    assert_equal 200, status
    assert_equal "text/css; charset=utf-8", headers["content-type"]
  end

  def test_assets_serves_nothing_else
    assert_equal 404, get("/../../hyperkit.rb").first
    assert_equal 404, get("/nope.js").first
    assert_equal 404, get("/").first
  end

  def test_assets_answers_head_with_no_body
    status, headers, body = get("/shell.js", "HEAD")
    assert_equal 200, status
    assert_empty body
    refute_equal "0", headers["content-length"]
  end

  def test_assets_takes_no_writes
    assert_equal 405, get("/shell.js", "POST").first
  end

  def test_the_import_map_names_every_script
    map = Hyperkit::Assets.importmap("/assets/hk")
    assert_equal "/assets/hk/turbo.js", map["hyperkit/turbo"]
    assert_equal "/assets/hk/navigation.js", map["hyperkit/navigation"]
    assert_equal Dir[File.expand_path("../app/assets/javascripts/hyperkit/*.js", __dir__)].size, map.size
  end
end

# Each layer loads on its own, with only the ones beneath it.
class LayersTest < Minitest::Test
  LIB = File.expand_path("../lib", __dir__)

  def loads(name, expect)
    script = %(require "#{name}"; print [#{expect.map { |c| "defined?(Hyperkit::#{c}) ? 1 : 0" }.join(", ")}].join)
    IO.popen([RbConfig.ruby, "-I", LIB, "-e", script], err: [:child, :out], &:read)
  end

  def test_the_core_is_ruby_alone
    assert_equal "11100", loads("hyperkit", %w[Shell Client Attributes Middleware Streams])
  end

  def test_the_rack_layer
    assert_equal "11110", loads("hyperkit/rack", %w[Client Middleware Assets Probe Streams])
  end

  def test_the_turbo_layer
    assert_equal "110", loads("hyperkit/turbo", %w[Client Streams Middleware])
  end

  def test_the_gem_without_rails_has_no_engine
    assert_equal "1110", loads("hyperkit-ruby", %w[Middleware Probe Streams Engine])
  end
end
