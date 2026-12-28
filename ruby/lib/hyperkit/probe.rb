require "json"
require "uri"

module Hyperkit
  # Where the reports of how a screen performs are kept.
  #
  # A page that carries `<meta name="shell:probe" content="/probe">` is
  # measured by the app while it shows, and posts one JSON report to that path
  # every ten seconds and when it goes away. The report's keys are in the
  # protocol, "How a screen performs".
  #
  # * Hyperkit::Probe::App takes a report (POST) and gives back the newest for
  #   each page (GET).
  # * A store keeps them. Hyperkit::Probe::FileStore, a JSON-lines file, is
  #   the one that ships; anything with `put(report, by)` and `latest` will do.
  # * `shell_probe_tags` (Hyperkit::Helpers) puts the meta tags on a page.
  module Probe
    # The page a report is of: its URL's path, so one page with any query is
    # one page.
    def self.page(report)
      url = report.is_a?(Hash) && report["url"]
      URI.parse(url).path if url.is_a?(String)
    rescue URI::InvalidURIError
      nil
    end
  end
end

require "hyperkit/probe/file_store"
require "hyperkit/probe/app"
