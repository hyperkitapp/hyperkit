require "test_helper"
require "support/bridge"
require "support/site"
require "tmpdir"

# The app's own scripts, Turbo and `hyperkit/turbo` in one page, in a browser:
# what the app is told as a person moves through a site that Turbo drives.
# Chrome is not WebKit, so this is not the app; it is the three scripts
# together, which nothing else here runs.
class TurboTest < Minitest::Test
  CHROME = [
    ENV["CHROME"],
    "/Applications/Google Chrome.app/Contents/MacOS/Google Chrome",
    *%w[google-chrome google-chrome-stable chromium chromium-browser].map { |name|
      ENV["PATH"].to_s.split(File::PATH_SEPARATOR).map { |dir| File.join(dir, name) }.find { |file| File.executable?(file) }
    }
  ].compact.find { |file| File.executable?(file) }

  def self.walk
    @walk ||= begin
      walk!
    rescue => error
      {"error" => "#{error.class}: #{error.message}"}
    end
  end

  def self.walk!
    begin
      # What the app's web view has that a browser has not: somewhere to post to.
      app = <<~JS + Bridge.mark
        window.__told = [];
        window.webkit = {messageHandlers: {shell: {postMessage: function (m) { window.__told.push(m); }}}};
      JS
      turbo = File.read(File.join(Gem.loaded_specs.fetch("turbo-rails").full_gem_path, "app/assets/javascripts/turbo.js"))
      site = Site.new(
        "/app.js" => app,
        "/bridge.js" => Bridge.script,
        "/turbo.js" => turbo,
        "/driver.js" => File.read(File.expand_path("support/driver.js", __dir__))
      )
      Dir.mktmpdir do |profile|
        chrome = spawn(CHROME, "--headless=new", "--disable-gpu", "--no-sandbox", "--no-first-run",
          "--user-data-dir=#{profile}", site.url, out: File::NULL, err: File::NULL)
        begin
          site.result.pop(timeout: 60) or raise "the browser sent nothing back in a minute"
        ensure
          Process.kill("TERM", chrome) rescue nil
          Process.wait(chrome) rescue nil
          site.stop
        end
      end
    end
  end

  def setup
    skip "the app's scripts are in the Hyperkit repository, not in the gem" unless Bridge.available?
    if CHROME.nil?
      raise "no Chrome to run the walk in" if ENV["HYPERKIT_REQUIRE_BROWSER"]
      skip "no Chrome to run the walk in (set CHROME to one)"
    end
    @walk = self.class.walk
    flunk @walk["error"] if @walk["error"]
  end

  def test_the_page_as_served_is_read_as_any_page_is
    assert_equal({"path" => "/", "present" => nil, "title" => "Inbox", "tabs" => %w[inbox settings], "header" => "Inbox"}, @walk["first"])
    assert_equal 0, @walk["firstLoading"], "the first load is WebKit's, not a round trip"
    assert_includes @walk["classes"], "shell-toolbar"
  end

  def test_a_link_that_says_how_it_opens_is_the_apps_and_turbo_leaves_it
    assert_equal [{"present" => "sheet", "path" => "/flow/1"}], @walk["sheetLink"]["asked"].map { |it| it.slice("present", "path") }
    assert @walk["sheetLink"]["stayed"], "Turbo followed a link the app took"
  end

  def test_a_deeper_link_with_no_word_is_pushed_and_turbo_leaves_it
    assert_equal [{"present" => "push", "path" => "/threads/7"}], @walk["deeperLink"]["asked"].map { |it| it.slice("present", "path") }
    assert @walk["deeperLink"]["stayed"]
  end

  def test_a_visit_is_followed_and_the_new_page_keeps_what_its_head_says
    assert_equal "/flow/1", @walk["inPlace"]["path"]
    assert_equal "sheet", @walk["inPlace"]["present"], "the page Turbo rendered lost its shell:present"
    assert_equal "Step 1", @walk["inPlace"]["title"]
    assert_equal %w[start:redirect stop], @walk["inPlace"]["loading"]
  end

  def test_a_form_that_comes_back_with_errors_is_still_the_page_it_was
    assert_equal "Name can't be blank", @walk["invalid"]["alert"]
    assert_equal ["/flow/1", "sheet"], @walk["invalid"].values_at("path", "present")
    assert_equal %w[start:submit stop], @walk["invalid"]["loading"]
  end

  def test_the_next_page_of_a_flow_and_the_way_back
    assert_equal ["/flow/2", "sheet"], @walk["next"].values_at("path", "present")
    assert_equal ["/flow/1", "sheet"], @walk["back"].values_at("path", "present")
  end

  def test_a_flows_landing_says_nothing_so_its_sheet_closes
    assert_equal ["/landing", nil, "Landing"], @walk["landing"].values_at("path", "present", "title")
    assert_equal %w[start:submit stop start:redirect stop], @walk["landing"]["loading"]
  end

  def test_the_app_takes_a_page_somewhere_in_place_through_turbo
    assert_equal ["/", %w[inbox settings]], @walk["go"].values_at("path", "tabs")
  end

  def test_a_link_that_names_a_method_is_turbos
    assert_equal "/landing", @walk["method"]["path"]
    assert_equal 0, @walk["methodAsked"]
  end

  def test_the_server_closes_a_page_and_opens_an_address_outside
    assert_equal [{"present" => "dismiss", "path" => "/"}], @walk["close"]["asked"].map { |it| it.slice("present", "path") }
    assert @walk["close"]["stayed"]
    assert_equal [{"present" => "external", "href" => "https://example.org/docs"}], @walk["outside"]["asked"].map { |it| it.slice("present", "href") }
    assert_equal [], @walk["insecure"]["asked"]
  end

  def test_a_covered_screen_lets_go_of_its_connection_and_takes_it_back
    assert_equal [], @walk["quiet"], "a page with nothing listening has no connection to let go of"
    assert_equal %w[disconnect disconnect connect], @walk["listening"]
  end
end
