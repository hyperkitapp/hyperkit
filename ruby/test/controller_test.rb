require "test_helper"

class ControllerTest < Minitest::Test
  Request = Struct.new(:user_agent)
  Response = Struct.new(:headers)

  class Pages
    def self.before_actions = @before_actions ||= []
    def self.before_action(**options, &block) = before_actions << [options, block]
    def self.helper_method(*names) = (@helpers ||= []).concat(names)
    def self.helpers = @helpers

    include Hyperkit::Controller

    shell_present :sheet, sheet: :fit, only: :new
    shell_minimum_build 12

    attr_reader :request, :response

    def initialize(agent)
      @request = Request.new(agent)
      @response = Response.new({})
    end

    def run = self.class.before_actions.each { |_, block| instance_exec(&block) }
  end

  def test_the_app_is_known_from_the_request
    page = Pages.new("Mozilla/5.0 (iPhone) Hyperkit/14")
    assert page.shell_app?
    assert_equal 14, page.shell_build
    assert page.shell_at_least?(14)
    refute Pages.new("Mozilla/5.0 Safari/604.1").shell_app?
  end

  def test_a_presentation_is_said_in_the_header_and_kept_for_the_page
    page = Pages.new(nil)
    page.run
    assert_equal({"x-shell-present" => "sheet", "x-shell-minimum-build" => "12"}, page.response.headers)
    assert_equal ["sheet", "fit"], [page.shell_presentation, page.shell_sheet]
    assert_equal [{only: :new}, {}], Pages.before_actions.map(&:first)
  end

  def test_a_presentation_the_header_cannot_say_is_said_by_the_page_alone
    page = Pages.new(nil)
    page.shell_present :push
    assert_equal({}, page.response.headers)
    assert_equal "push", page.shell_presentation
    assert_raises(ArgumentError) { page.shell_present :drawer }
  end

  def test_views_can_ask_too
    assert_includes Pages.helpers, :shell_app?
  end
end
