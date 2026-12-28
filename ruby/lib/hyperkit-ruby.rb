# What `gem "hyperkit-ruby"` loads: every layer this app can use. To take
# fewer, say `require: "hyperkit"` (or "hyperkit/rack") in the Gemfile.
require "hyperkit/rack"
require "hyperkit/turbo"
require "hyperkit/rails" if defined?(::Rails::Engine)
