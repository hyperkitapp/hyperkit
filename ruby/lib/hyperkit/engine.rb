module Hyperkit
  # In a Rails app: the helpers in every view, Hyperkit::Controller in every
  # controller, and the JavaScript and CSS where the asset pipeline and
  # importmap-rails find them (`hyperkit/turbo`, `hyperkit/shell`,
  # `hyperkit/shell.css`).
  class Engine < ::Rails::Engine
    initializer "hyperkit.helpers" do
      ActiveSupport.on_load(:action_view) { include Hyperkit::Helpers }
      ActiveSupport.on_load(:action_controller_base) { include Hyperkit::Controller }
    end

    initializer "hyperkit.importmap", before: "importmap" do |app|
      if app.config.respond_to?(:importmap)
        app.config.importmap.paths << root.join("config/importmap.rb")
        app.config.importmap.cache_sweepers << root.join("app/assets/javascripts")
      end
    end
  end
end
