require "test_helper"
require "stringio"
require "tmpdir"

class ProbeTest < Minitest::Test
  def setup
    @dir = Dir.mktmpdir
    @path = File.join(@dir, "probes", "reports.jsonl")
  end

  def teardown = FileUtils.remove_entry(@dir)

  def store(**options) = Hyperkit::Probe::FileStore.new(path: @path, **options)

  def report(path, **more) = {"v" => 1, "url" => "https://shop.test#{path}"}.merge(more.transform_keys(&:to_s))

  def post(app, body)
    app.call("REQUEST_METHOD" => "POST", "PATH_INFO" => "/", "rack.input" => StringIO.new(body))
  end

  def test_a_report_is_kept_with_who_sent_it_and_when
    assert store.put(report("/basket"), "sam")
    kept = JSON.parse(File.read(@path))
    assert_equal "sam", kept["by"]
    assert_match(/\A\d{4}-\d\d-\d\dT\d\d:\d\d:\d\dZ\z/, kept["received"])
  end

  def test_the_newest_report_of_each_page_newest_first
    store.put(report("/basket", n: 1))
    store.put(report("/shop", n: 2))
    store.put(report("/basket?promo=1", n: 3))
    assert_equal [3, 2], store.latest.map { |it| it["n"] }
  end

  def test_a_report_too_long_or_of_another_version_is_dropped
    refute store(max_report: 50).put(report("/basket", note: "x" * 100))
    refute store.put({"v" => 2, "url" => "https://shop.test/"})
    refute store.put("not a report")
    assert_equal [], store.latest
  end

  def test_a_full_file_is_started_again_and_the_old_one_kept
    small = store(max_bytes: 10)
    small.put(report("/one"))
    small.put(report("/two"))
    assert_equal File.join(@dir, "probes", "reports.1.jsonl"), small.rotated
    assert_includes File.read(small.rotated), "/one"
    assert_equal ["/two"], small.latest.map { |it| Hyperkit::Probe.page(it) }
  end

  def test_the_endpoint_keeps_who_sent_it_and_gives_the_reports_back
    app = Hyperkit::Probe::App.new(store: store, who: ->(env) { env["who"] })
    status, = app.call("REQUEST_METHOD" => "POST", "PATH_INFO" => "", "who" => "sam",
      "rack.input" => StringIO.new(JSON.generate(report("/basket"))))
    assert_equal 204, status

    status, headers, body = app.call("REQUEST_METHOD" => "GET", "PATH_INFO" => "")
    assert_equal 200, status
    assert_equal "no-store", headers["cache-control"]
    assert_equal ["sam"], JSON.parse(body.join).map { |it| it["by"] }
  end

  def test_a_body_too_long_is_refused_and_another_path_is_not_found
    app = Hyperkit::Probe::App.new(store: store, max_body: 20)
    assert_equal 400, post(app, JSON.generate(report("/basket"))).first
    assert_equal 404, app.call("REQUEST_METHOD" => "GET", "PATH_INFO" => "/else").first
  end
end
