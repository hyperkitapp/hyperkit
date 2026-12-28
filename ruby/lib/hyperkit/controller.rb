module Hyperkit
  # What a controller says to the app. In a Rails app it is in every
  # controller.
  #
  #   class BillingController < ApplicationController
  #     shell_present :sheet                      # every page of the flow
  #
  #     def show
  #       @legacy = !shell_at_least?(14)
  #     end
  #   end
  #
  # and once, in the layout's `<head>`: `<%= hyperkit_meta_tags %>`. A page
  # Turbo renders has no response the app can see, so its presentation has to
  # be in the page too. `shell_present` says both.
  module Controller
    def self.included(base)
      base.extend(ClassMethods)
      if base.respond_to?(:helper_method)
        base.helper_method :shell_client, :shell_app?, :shell_build, :shell_at_least?, :shell_presentation, :shell_sheet
      end
    end

    module ClassMethods
      # `shell_present :sheet, only: %i[new create]`: the instance method, as
      # a `before_action`.
      def shell_present(value, sheet: nil, **options)
        before_action(**options) { shell_present(value, sheet: sheet) }
      end

      # The oldest build of the app this controller still serves.
      def shell_minimum_build(build, **options)
        before_action(**options) { shell_minimum_build(build) }
      end
    end

    # Who is asking: the one Hyperkit::Middleware made, if it ran.
    def shell_client = request.env[Middleware::CLIENT] || Client.of(request)

    # Whether this request is from the app.
    def shell_app?(product = nil) = Shell.app?(request, product)

    # The app's build, or nil in a browser.
    def shell_build(product = nil) = Shell.build(request, product)

    # Whether this is the app, at this build or a later one.
    def shell_at_least?(build, product = nil) = Shell.at_least?(request, build, product)

    # How this page is presented: in the response's `X-Shell-Present` when it
    # is one the app reads there (`sheet`, `popover`, `external`), and in the
    # page, through `hyperkit_meta_tags`. `sheet: :fit` is a sheet only as
    # tall as the page.
    def shell_present(value, sheet: nil)
      @shell_presentation = Attributes.presentation(value)
      @shell_sheet = sheet&.to_s
      if Shell::PRESENTS.include?(@shell_presentation)
        Shell.put_present(response.headers, @shell_presentation)
      end
      @shell_presentation
    end

    # The oldest build of the app this server still serves. An app below it
    # shows an update card instead of the page.
    def shell_minimum_build(build)
      Shell.put_minimum_build(response.headers, build)
    end

    def shell_presentation = @shell_presentation
    def shell_sheet = @shell_sheet
  end
end
