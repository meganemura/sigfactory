# frozen_string_literal: true

# Reads the full key of four kinds of key on the installed Action Pack.
#
# Boundary: it makes a controller of its own, and reads and writes no cache.

require_relative "../../../conformance"

Contracts::Conformance.run("fragment_keys", application: false, plan: :required) do |check|
  require "action_controller"

  %w[RAILS_CACHE_ID RAILS_APP_VERSION].each { ENV.delete(_1) }
  shelf = Class.new(ActionController::Base) do
    fragment_cache_key "shelf"
    def url_for(_) = "http://shop.example/cards"
  end.new
  keys = nil
  check.observing { keys = ["card", ["card", 1], nil, { action: "index" }].map { shelf.combined_fragment_cache_key(_1) } }
  check.saw(classes: keys.map { _1.class.name }, sizes: keys.map(&:size))
end
