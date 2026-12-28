require "fileutils"
require "json"
require "time"

module Hyperkit
  module Probe
    # Probe reports as lines of a JSON file, one report a line, with who sent
    # it ("by") and when it came ("received", ISO 8601, UTC).
    #
    #   Hyperkit::Probe::FileStore.new(path: Rails.root.join("tmp/probes/reports.jsonl"))
    #
    # * `path`: the file. Its folder is made when the first report comes.
    # * `max_bytes`: past this size the file is started again, the old one
    #   kept as `<name>.1<ext>`, replacing any older one. Default 5 MB.
    # * `max_report`: a report whose line is longer than this is dropped.
    #   Default 200 KB.
    # * `lines`: how many of the newest lines `latest` reads. Default 2000.
    #
    # Anything but a version-1 report (`"v" => 1`) is dropped: a later version
    # may mean other things by the same keys.
    class FileStore
      def initialize(path:, max_bytes: 5_000_000, max_report: 200_000, lines: 2000)
        @path = path.to_s
        @max_bytes = max_bytes
        @max_report = max_report
        @lines = lines
      end

      # Keep a report, sent by `by` (a name, an id, nil). False when the
      # report is dropped.
      def put(report, by = nil)
        return false unless report.is_a?(Hash) && report["v"] == 1

        line = JSON.generate(report.merge("by" => by, "received" => Time.now.utc.iso8601))
        return false if line.bytesize > @max_report

        FileUtils.mkdir_p(File.dirname(@path))
        rotate
        File.write(@path, "#{line}\n", mode: "a")
        true
      end

      # The newest report for each page, newest first.
      def latest
        return [] unless File.exist?(@path)

        File.readlines(@path, chomp: true).reject(&:empty?).last(@lines).filter_map { |line|
          report = JSON.parse(line) rescue nil
          report if report.is_a?(Hash)
        }.reverse.uniq { |report| Probe.page(report) }
      end

      # Where the reports are moved when the file is started again:
      # `reports.jsonl` to `reports.1.jsonl`.
      def rotated
        extension = File.extname(@path)
        "#{@path.delete_suffix(extension)}.1#{extension}"
      end

      private
        def rotate
          File.rename(@path, rotated) if File.exist?(@path) && File.size(@path) > @max_bytes
        end
    end
  end
end
