require "webrick"

# A small site that changes its pages with Turbo, served for one test: a home
# page with tabs, a flow of two pages shown in a sheet, and its landing.
class Site
  JAVASCRIPTS = File.expand_path("../../app/assets/javascripts", __dir__)

  attr_reader :result

  def initialize(scripts)
    @scripts = scripts
    @result = Queue.new
    @server = WEBrick::HTTPServer.new(Port: 0, BindAddress: "127.0.0.1", Logger: WEBrick::Log.new(File::NULL), AccessLog: [])
    @server.mount_proc("/") { |request, response| answer(request, response) }
    @thread = Thread.new { @server.start }
  end

  def url = "http://127.0.0.1:#{@server.config[:Port]}/"

  def stop
    @server.shutdown
    @thread.join
  end

  private
    def answer(request, response)
      path = request.path
      response["cache-control"] = "no-store"

      if @scripts.key?(path)
        script response, @scripts[path]
      elsif path.start_with?("/hyperkit/")
        script response, File.read(File.join(JAVASCRIPTS, path))
      elsif path == "/__result"
        @result << JSON.parse(request.body)
        response.status = 204
      elsif request.request_method == "POST"
        post request, response
      else
        page response, path
      end
    end

    def script(response, body)
      response["content-type"] = "text/javascript"
      response.body = body
    end

    def post(request, response)
      case request.path
      when "/flow"
        if request.query["name"].to_s.empty?
          response.status = 422
          html response, flow_1(error: "Name can't be blank")
        else
          redirect response, "/landing"
        end
      when "/threads/7/archive" then redirect response, "/landing"
      else response.status = 404
      end
    end

    def redirect(response, to)
      response.status = 303
      response["location"] = to
    end

    def page(response, path)
      case path
      when "/" then html response, home
      when "/flow/1" then html response, flow_1
      when "/flow/2" then html response, layout("Step 2", %(<h1>Step 2</h1>), sheet: true)
      when "/landing" then html response, layout("Landing", %(<h1>Landing</h1><a id="home" href="/" data-shell="inline">Home</a>))
      when "/threads/7" then html response, layout("Thread", %(<h1>Thread 7</h1>))
      else response.status = 404
      end
    end

    def html(response, body)
      response["content-type"] = "text/html; charset=utf-8"
      response.body = body
    end

    def home
      layout "Inbox", <<~HTML
        <nav data-shell-tabs>
          <a href="/" data-shell-tab="inbox" data-shell-icon="bubble" aria-current="page">Inbox</a>
          <a href="/settings" data-shell-tab="settings" data-shell-icon="gear">Settings</a>
        </nav>
        <header data-shell-chrome="header"><span data-shell-title>Inbox</span></header>
        <a id="sheet" href="/flow/1" data-shell="sheet">New, in a sheet</a>
        <a id="flow" href="/flow/1" data-shell="inline">New, in place</a>
        <a id="deeper" href="/threads/7">Thread 7</a>
        <a id="archive" href="/threads/7/archive" data-turbo-method="post">Archive</a>
      HTML
    end

    def flow_1(error: nil)
      layout "Step 1", <<~HTML, sheet: true
        <h1>Step 1</h1>
        #{%(<p role="alert">#{error}</p>) if error}
        <form id="form" action="/flow" method="post"><input name="name"><button>Save</button></form>
        <a id="next" href="/flow/2" data-shell="inline">Next</a>
      HTML
    end

    # Every page of the flow says it is a sheet, in its <head>, as
    # `hyperkit_meta_tags` writes it.
    def layout(title, body, sheet: false)
      <<~HTML
        <!doctype html>
        <html>
        <head>
          <meta charset="utf-8">
          <title>#{title}</title>
          <script src="/app.js"></script>
          <script type="importmap">{"imports": {"@hotwired/turbo": "/turbo.js", "hyperkit/turbo": "/hyperkit/turbo.js", "hyperkit/navigation": "/hyperkit/navigation.js"}}</script>
          <script type="module" src="/driver.js"></script>
          <script src="/bridge.js" defer></script>
          #{%(<meta name="shell:present" content="sheet">) if sheet}
        </head>
        <body>
        #{body}
        </body>
        </html>
      HTML
    end
end
