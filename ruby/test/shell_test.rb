require "test_helper"

class ShellTest < Minitest::Test
  AGENT = "Mozilla/5.0 (iPhone; CPU iPhone OS 26_0 like Mac OS X) AppleWebKit/605.1.15 (KHTML, like Gecko) Mobile/15E148 MyAppShell/14"
  Request = Struct.new(:user_agent)

  def teardown = Hyperkit.product = nil

  def test_a_request_a_rack_env_and_a_string_are_all_read
    assert_equal 14, Hyperkit::Shell.build(Request.new(AGENT), "MyAppShell")
    assert_equal 14, Hyperkit::Shell.build({"HTTP_USER_AGENT" => AGENT}, "MyAppShell")
    assert_equal 14, Hyperkit::Shell.build(AGENT, "MyAppShell")
    refute Hyperkit::Shell.app?(Object.new, "MyAppShell")
    refute Hyperkit::Shell.app?({}, "MyAppShell")
  end

  def test_the_product_is_named_once_else_is_hyperkits_default
    assert_equal 2, Hyperkit::Shell.build("Mozilla/5.0 Hyperkit/2")
    Hyperkit.product = "MyAppShell"
    assert_equal 14, Hyperkit::Shell.build(AGENT)
    refute Hyperkit::Shell.app?("Mozilla/5.0 Hyperkit/2")
  end

  def test_a_build_to_compare_with_is_a_whole_number
    assert_raises(ArgumentError) { Hyperkit::Shell.at_least?(AGENT, "14", "MyAppShell") }
  end

  def test_the_headers_are_put_on_a_response
    headers = {}
    Hyperkit::Shell.put_present(headers, :sheet)
    Hyperkit::Shell.put_minimum_build(headers, 12)
    assert_equal({"x-shell-present" => "sheet", "x-shell-minimum-build" => "12"}, headers)
  end
end
