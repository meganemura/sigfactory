# frozen_string_literal: true

require_relative "../../../conformance"

Contracts::Conformance.run("application_cache", on: :archives, dependencies_of: %w[railties]) do |check|
  require "rails"

  check.observing do
    Rails.cache = ActiveSupport::Cache::MemoryStore.new
    store = ActiveSupport::Cache::Store === Rails.cache
    Rails.cache = 7
    replacement = Rails.cache == 7
    Rails.cache = nil
    check.saw(store: store, replacement: replacement, absent: Rails.cache.nil?)
  end
end
