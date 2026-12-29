# frozen_string_literal: true

# Runs the calls of the contract, in order, on a memory store and on a null
# store of its own, and hands the contract what each call gave. It loads no
# application and leaves the application's own cache alone. The clock is
# moved, not waited for.

require_relative "../../../conformance"
require_relative "cache_calls"

Contracts::Conformance.run("cache_calls", application: false, plan: :required) do |check|
  require "active_support"
  require "active_support/cache"
  require "active_support/testing/time_helpers"

  clock = Object.new.extend(ActiveSupport::Testing::TimeHelpers)
  worth = ->(word) { word == "nil" ? nil : word.to_sym }
  asked = lambda do |store, call, key = nil, word = nil|
    next clock.travel(120).to_s if call == "wait"

    ran = false
    given = case call
    when "write" then store.write(key, worth[word])
    when "write_new" then store.write(key, worth[word], unless_exist: true)
    when "fetch" then store.fetch(key) { ran = true; worth[word] }
    when "fetch_some" then store.fetch(key, skip_nil: true) { ran = true; worth[word] }
    else store.public_send(call, key)
    end
    [given.nil? ? "nil" : given, ("ran" if ran)].compact.join(" ")
  end

  results = check.observing do
    check.holds("read gives a copy, so a change of it leaves the store alone") do
      store = ActiveSupport::Cache::MemoryStore.new
      store.write("list", [1])
      store.read("list") << 2
      store.read("list") == [1]
    end
    check.holds("fetch with no block is a read") do
      store = ActiveSupport::Cache::MemoryStore.new
      store.write("a", :one)
      [store.fetch("a"), store.fetch("b")] == [:one, nil]
    end
    { "memory" => ActiveSupport::Cache::MemoryStore, "null" => ActiveSupport::Cache::NullStore }.transform_values do |kind|
      Contracts::CacheCalls::RUNS.transform_values do |calls|
        store = kind.new(expires_in: 60)
        calls.map { |call, *words| asked.call(store, call, *words) }
      ensure
        clock.travel_back
      end
    end
  end
  check.saw(results:)
end
