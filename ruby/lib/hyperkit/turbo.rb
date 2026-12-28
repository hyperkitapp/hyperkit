require "hyperkit"

# Hyperkit for Turbo. Most of it is JavaScript: `hyperkit/turbo` tells the
# app when Turbo has changed the page (app/assets/javascripts/hyperkit).
# This is the server's half: what it says to a page that is already open, as
# Turbo Streams. It needs neither Rails nor turbo-rails.
require "hyperkit/streams"
