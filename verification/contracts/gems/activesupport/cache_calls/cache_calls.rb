# frozen_string_literal: true

# The contract of fetch, read, write, exist?, and delete of a cache store,
# as Rails.cache answers them. README.md beside this file says what it
# stands on.
#
# Boundary: this file names the methods and their bodies, and nothing of
# the application. It writes no signature and gives the gem no type. It
# loads no gem; cache_calls_conformance.rb runs the stores.

require_relative "../../../contract"

module Contracts
  class CacheCalls < Contract
    about "read gives the value or nil, fetch the value that is kept or the one of its block, and write, exist?, and delete true or false; a nil that was written is kept, and the null store says true and keeps nothing, but for the local cache of a request, inside which it keeps what was written."

    stands_on "activesupport",
      "lib/active_support/cache.rb" => [
        "ActiveSupport::Cache::Store#fetch: get_entry_value(entry, name, options)",
        "ActiveSupport::Cache::Store#fetch: save_block_result_to_cache(name, key, options, &block)",
        "ActiveSupport::Cache::Store#read: entry.value",
        "ActiveSupport::Cache::Store#write: write_entry(key, entry, **options)",
        "ActiveSupport::Cache::Store#exist?: (entry && !entry.expired? && !entry.mismatched?(normalize_version(name, options))) || false",
        "ActiveSupport::Cache::Store#delete: delete_entry(key, **options)",
        "ActiveSupport::Cache::Store#save_block_result_to_cache: write(name, result, options) unless result.nil? && options[:skip_nil]",
        "ActiveSupport::Cache::Store#handle_expired_entry: delete_entry(key, **options)"
      ],
      "lib/active_support/cache/memory_store.rb" => [
        "ActiveSupport::Cache::MemoryStore#read_entry: entry = deserialize_entry(payload)",
        "ActiveSupport::Cache::MemoryStore#write_entry: return false if options[:unless_exist] && exist?(key, namespace: nil)",
        "ActiveSupport::Cache::MemoryStore#delete_entry: !!payload"
      ],
      "lib/active_support/cache/null_store.rb" => [
        "ActiveSupport::Cache::NullStore#read_entry: deserialize_entry(read_serialized_entry(key))",
        "ActiveSupport::Cache::NullStore#write_serialized_entry: true",
        "ActiveSupport::Cache::NullStore#delete_entry: false"
      ],
      # Both stores prepend LocalCache, whose defs of these names answer
      # first and hand on what the store's own def returns.
      "lib/active_support/cache/strategy/local_cache.rb" => [
        "ActiveSupport::Cache::Strategy::LocalCache#write_serialized_entry: if return_value = super",
        "ActiveSupport::Cache::Strategy::LocalCache#delete_entry: local_cache.delete_entry(key) if local_cache"
      ]
    at_run_time "Rails.cache", guarded: "the store decides what is kept; the conformance runs the memory store and the null store, and the model speaks of those two alone"
    at_run_time "whether a local cache is around the calls, as in a request", guarded: "the model speaks of calls outside one; the conformance holds that the memory store gives the same inside, and that the null store keeps there"
    at_run_time "the time", free: "the model takes whether an entry has run out"
    observed_by "cache_calls_conformance"

    # The calls of each run in order, and what each gave: a value, nil, true,
    # or false, and for fetch whether the block ran.
    RUNS = {
      "nothing is there" => [%w[read a], %w[exist? a], %w[delete a]],
      "a value" => [%w[write a one], %w[read a], %w[exist? a], %w[fetch a two], %w[read b], %w[delete a], %w[read a], %w[delete a]],
      "a written nil" => [%w[write a nil], %w[read a], %w[exist? a], %w[fetch a two], %w[delete a]],
      "fetch keeps" => [%w[fetch a one], %w[fetch a two], %w[read a], %w[fetch b nil], %w[exist? b], %w[fetch b one]],
      "fetch with skip_nil:" => [%w[fetch_some a nil], %w[exist? a], %w[fetch_some a one], %w[fetch_some a two]],
      "write with unless_exist:" => [%w[write_new a one], %w[write_new a two], %w[read a], %w[write a two], %w[read a]],
      "an entry that ran out" => [%w[write a one], %w[wait], %w[exist? a], %w[delete a], %w[write a one], %w[wait], %w[read a], %w[delete a], %w[write a one], %w[wait], %w[fetch a two], %w[read a],
        %w[wait], %w[write_new a one]]
    }.freeze
    SEEN = {
      results: {
        "memory" => {
          "nothing is there" => %w[nil false false], "a value" => %w[true one true one nil true nil false], "a written nil" => %w[true nil true nil true],
          "fetch keeps" => ["one ran", "one", "one", "nil ran", "true", "nil"], "fetch with skip_nil:" => ["nil ran", "false", "one ran", "one"],
          "write with unless_exist:" => %w[true false one true two],
          "an entry that ran out" => ["true", "", "false", "true", "true", "", "nil", "false", "true", "", "two ran", "two", "", "true"]
        },
        "null" => {
          "nothing is there" => %w[nil false false], "a value" => ["true", "nil", "false", "two ran", "nil", "false", "nil", "false"],
          "a written nil" => ["true", "nil", "false", "two ran", "false"],
          "fetch keeps" => ["one ran", "two ran", "nil", "nil ran", "false", "one ran"], "fetch with skip_nil:" => ["nil ran", "false", "one ran", "two ran"],
          "write with unless_exist:" => %w[true true nil true nil],
          "an entry that ran out" => ["true", "", "false", "false", "true", "", "nil", "false", "true", "", "two ran", "nil", "", "true"]
        }
      }
    }.freeze
    CALLS = { "read" => "read", "exist?" => "exist", "delete" => "delete", "write" => "write", "write_new" => "writeNew", "fetch" => "fetch", "fetch_some" => "fetchSome", "wait" => "wait" }.freeze

    def self.write(page)
      page.observed(**SEEN)
      nil
    end

    def self.certify(lean, report, _signatures)
      results = report.fetch("observations").fetch("results")
      rows = SEEN.fetch(:results).keys.flat_map do |store|
        RUNS.keys.map do |name|
          gave = results.fetch(store).fetch(name)
          calls = RUNS.fetch(name).map { |call, *words| "(#{[".#{CALLS.fetch(call)}", *words.map { value(_1) }].join(" ")})" }
          lean.tuple(lean.tag(store), lean.list(calls), lean.list(gave.map { result(_1) }))
        end
      end
      lean.decide "agrees", lean.list(rows), about: "Each call of a store gave what the model gives, on what the calls before it left."
    end

    def self.value(word) = word == "nil" ? ".nothing" : ".#{word}"
    private_class_method :value

    def self.result(seen)
      word, ran = seen.split
      return ".nothing" unless word
      return "(.answer #{word})" if %w[true false].include?(word)

      "(.value #{value(word)} #{ran == "ran"})"
    end
    private_class_method :result

    def self.examples(_probe, _report) = nil
  end
end
