# frozen_string_literal: true

# Runs the calls of the contract, in order, on a memory store and on a null
# store of its own, and hands the contract what each call gave. It loads no
# application and leaves the application's own cache alone. The clock is
# moved, not waited for. It also calls both inside a local cache, which
# Rails puts around a request.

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
    check.holds("inside a local cache, as in a request, the null store keeps what was written, and drops it at the end") do
      store = ActiveSupport::Cache::NullStore.new
      inside = store.with_local_cache { [store.fetch("a") { :one }, store.fetch("a") { :two }, store.read("a"), store.exist?("a")] }
      [inside, store.read("a")] == [[:one, :one, :one, true], nil]
    end
    check.holds("inside a local cache the memory store gives what it gives outside") do
      Contracts::CacheCalls::RUNS.all? do |name, calls|
        store = ActiveSupport::Cache::MemoryStore.new(expires_in: 60)
        store.with_local_cache { calls.map { |call, *words| asked.call(store, call, *words) } } == Contracts::CacheCalls::SEEN.dig(:results, "memory", name)
      ensure
        clock.travel_back
      end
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
