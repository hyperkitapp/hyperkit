require "json"

module Hyperkit
  module Probe
    # Takes the probe's reports and gives back the newest for each page: a
    # Rack app, mounted where your pages' `shell:probe` meta says.
    #
    #   # config/routes.rb
    #   mount Hyperkit::Probe::App.new(
    #     store: Hyperkit::Probe::FileStore.new(path: Rails.root.join("tmp/probes/reports.jsonl")),
    #     who: ->(env) { env["warden"]&.user&.email }
    #   ) => "/probe"
    #
    # * `POST /probe` keeps the report in the body: 204 when kept, 422 when
    #   the store dropped it (not version 1, too large), 400 when the body is
    #   not a JSON object.
    # * `GET /probe` answers with a JSON list, the newest report for each
    #   page, newest first. This is what an agent reads.
    #
    # The report comes by `navigator.sendBeacon`, which sends the page's
    # cookies but cannot send a CSRF token; a mounted Rack app is not asked
    # for one. Do mount it behind the sign-in your pages have (a routing
    # constraint, or `who` returning nil for a stranger and your own check in
    # front): the reports describe your pages, and the route takes writes.
    class App
      def initialize(store:, who: nil, max_body: 1_000_000)
        @store = store
        @who = who
        @max_body = max_body
      end

      def call(env)
        return [404, {}, []] unless ["", "/"].include?(env["PATH_INFO"].to_s)

        case env["REQUEST_METHOD"]
        when "POST" then take(env)
        when "GET", "HEAD" then give
        else [405, {"allow" => "GET, POST"}, []]
        end
      end

      private
        def take(env)
          report = report(env)
          return [400, {}, []] unless report

          [@store.put(report, @who&.call(env)) ? 204 : 422, {}, []]
        end

        def give
          [200, {"content-type" => "application/json", "cache-control" => "no-store"}, [JSON.generate(@store.latest)]]
        end

        def report(env)
          input = env["rack.input"]
          return unless input

          input.rewind if input.respond_to?(:rewind)
          body = input.read(@max_body + 1).to_s
          return if body.bytesize > @max_body

          report = JSON.parse(body)
          report if report.is_a?(Hash)
        rescue JSON::ParserError
          nil
        end
    end
  end
end
