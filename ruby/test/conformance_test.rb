require "test_helper"
require "stringio"
require "tmpdir"

# The same cases the Elixir package is held to (conformance/): a difference
# between the two packages fails in one of them.
class ConformanceTest < Minitest::Test
  SHELL = Conformance.read("shell.json")
  MARKUP = Conformance.read("markup.json")
  PROBE = Conformance.read("probe.json")

  def setup
    skip "conformance/ is in the Hyperkit repository, not in the gem" unless SHELL && MARKUP && PROBE
  end

  def view = @view ||= Class.new(ActionView::Base) { include Hyperkit::Helpers }.empty

  # The attributes of the first `name` tag, bare ones as "".
  def attributes(html, name)
    tag = html[/<#{name}(\s[^>]*)?>/] or flunk "no <#{name}> in #{html}"
    tag.scan(/([^\s=<>\/]+)(?:="([^"]*)")?/).drop(1).to_h { |key, value| [key, value.to_s] }
  end

  def test_the_app_is_known_by_its_user_agent
    SHELL["agents"].each do |it|
      agent, product, says = it.values_at("agent", "product", "says")
      assert_equal it["app"], Hyperkit::Shell.app?(agent, product), says
      if it["build"].nil?
        assert_nil Hyperkit::Shell.build(agent, product), says
      else
        assert_equal it["build"], Hyperkit::Shell.build(agent, product), says
      end
      it["at_least"].each do |build, answer|
        assert_equal answer, Hyperkit::Shell.at_least?(agent, Integer(build), product), "#{says}: at least #{build}"
      end
    end
  end

  def test_a_presentation_is_sent_as_the_header_the_app_reads_and_only_one_it_reads
    present = SHELL["present"]
    present["sent"].each do |value|
      assert_equal({present["header"] => value}, Hyperkit::Shell.put_present({}, value))
      assert_equal({present["header"] => value}, Hyperkit::Shell.put_present({}, value.to_sym))
    end
    (present["refused"] + [nil]).each do |value|
      assert_raises(ArgumentError, value.inspect) { Hyperkit::Shell.put_present({}, value) }
    end
  end

  def test_the_oldest_build_served_is_a_whole_number_of_0_or_more
    minimum = SHELL["minimum_build"]
    minimum["sent"].each do |build|
      assert_equal({minimum["header"] => build.to_s}, Hyperkit::Shell.put_minimum_build({}, build))
    end
    (minimum["refused"] + [nil]).each do |build|
      assert_raises(ArgumentError, build.inspect) { Hyperkit::Shell.put_minimum_build({}, build) }
    end
  end

  def test_a_finished_page_closes_to_a_path_of_this_site
    SHELL["close"]["taken"].each { |to| assert_includes Hyperkit::Streams.close(to), %(action="shell_close") }
    (SHELL["close"]["refused"] + [nil]).each do |to|
      assert_raises(ArgumentError, to.inspect) { Hyperkit::Streams.close(to) }
    end
  end

  def test_only_an_https_address_is_opened_outside
    SHELL["open_outside"]["taken"].each { |url| assert_includes Hyperkit::Streams.open_outside(url), %(url="#{url}") }
    (SHELL["open_outside"]["refused"] + [nil]).each do |url|
      assert_raises(ArgumentError, url.inspect) { Hyperkit::Streams.open_outside(url) }
    end
  end

  def test_every_declaration_writes_the_attributes_the_protocol_names
    MARKUP.each do |it|
      options = it["with"].transform_keys(&:to_sym)
      html = if it["component"] == "probe"
        view.shell_probe_tags(options.fetch(:path))
      else
        view.public_send("shell_#{it["component"]}", **options) { "" }
      end
      assert_equal it["attributes"], attributes(html, it["tag"]), it["says"]
    end
  end

  def test_every_declaration_is_the_same_as_a_hash_of_attributes
    MARKUP.reject { |it| it["component"] == "probe" }.each do |it|
      options = it["with"].transform_keys(&:to_sym)
      written = Hyperkit::Attributes.public_send(it["component"], **options).transform_keys(&:to_s)
      written["type"] = "button" if it["tag"] == "button"
      assert_equal it["attributes"], written, it["says"]
    end
  end

  def test_the_probe_answers_as_every_package_does
    Dir.mktmpdir do |dir|
      store = Hyperkit::Probe::FileStore.new(path: File.join(dir, "reports.jsonl"))
      app = Hyperkit::Probe::App.new(store: store)
      PROBE["answers"].each do |it|
        env = {"REQUEST_METHOD" => it["method"], "PATH_INFO" => "", "rack.input" => StringIO.new(it["body"].to_s)}
        assert_equal it["status"], app.call(env).first, it["says"]
      end
    end
    assert_equal PROBE["page"], Hyperkit::Probe.page(PROBE["report"])
  end
end
