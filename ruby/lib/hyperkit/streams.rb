require "cgi"

module Hyperkit
  # Two things a server says to a page that is already open, as Turbo Streams.
  # The page hears them once `hyperkit/turbo` has started.
  #
  #   render turbo_stream: Hyperkit::Streams.close(orders_path)
  module Streams
    module_function

    # This page is finished: the app closes whatever holds it (a sheet, a
    # popover, the screen pushed for it, its own window). With nothing to
    # close, and in a browser, the page goes to `to`: a path of this site.
    def close(to = "/")
      unless to.is_a?(String) && to.start_with?("/") && !to.start_with?("//")
        raise ArgumentError, "a page closes to a path of this site, got: #{to.inspect}"
      end

      stream("shell_close", "to", to)
    end

    # Opens an https address outside: the system's browser from the app, a new
    # tab from a browser (which may block one nobody clicked for).
    def open_outside(url)
      unless url.is_a?(String) && url.start_with?("https://")
        raise ArgumentError, "only an https address is opened outside, got: #{url.inspect}"
      end

      stream("shell_open", "url", url)
    end

    def stream(action, name, value)
      html = %(<turbo-stream action="#{action}" #{name}="#{CGI.escapeHTML(value)}"></turbo-stream>)
      html.respond_to?(:html_safe) ? html.html_safe : html
    end
    private_class_method :stream
  end
end
