# frozen_string_literal: true

# The contract of a block that runs with the query cache on or off:
# uncached and cache on a model class give what the block gives.
# README.md beside this file says what it stands on.
#
# Boundary: this file names the methods and their bodies, and nothing of
# the application. It loads no gem; query_cache_blocks_conformance.rb runs
# the blocks.

require_relative "../../../contract"

module Contracts
  class QueryCacheBlocks < Contract
    about "uncached and cache on a model class run their block once and give what it gives, nil and false too."

    OWNER = "ActiveRecord::QueryCache::ClassMethods"
    POOL = "ActiveRecord::ConnectionAdapters::QueryCache::ConnectionPoolConfiguration"
    stands_on "activerecord",
      "lib/active_record/query_cache.rb" => [
        "ActiveRecord::QueryCache::ClassMethods#uncached: connection_pool.disable_query_cache(dirties: dirties, &block)",
        "ActiveRecord::QueryCache::ClassMethods#uncached: yield",
        "ActiveRecord::QueryCache::ClassMethods#cache: pool.enable_query_cache(&block)",
        "ActiveRecord::QueryCache::ClassMethods#cache: yield"
      ],
      "lib/active_record/connection_adapters/abstract/query_cache.rb" => [
        "ActiveRecord::ConnectionAdapters::QueryCache::ConnectionPoolConfiguration#disable_query_cache: yield",
        "ActiveRecord::ConnectionAdapters::QueryCache::ConnectionPoolConfiguration#disable_query_cache: cache.enabled, cache.dirties = old_enabled, old_dirties",
        "ActiveRecord::ConnectionAdapters::QueryCache::ConnectionPoolConfiguration#enable_query_cache: yield",
        "ActiveRecord::ConnectionAdapters::QueryCache::ConnectionPoolConfiguration#enable_query_cache: cache.enabled, cache.dirties = old_enabled, old_dirties"
      ]
    at_run_time "whether the class has a connection or a configuration", free: "it chooses between the pool, which yields, and a yield of its own"
    at_run_time "the query cache of the pool", free: "the pool sets it and sets it back; neither is what the method gives"
    observed_by "query_cache_blocks_conformance"
    assumes "the pool of a model's connection is one of Active Record's own classes"

    # The block is written as one that may be missing, though a call with none
    # raises and gives nothing. The checkers type `&method(:one)` as a Proc and
    # a block handed on as one that may be nil, and refuse both for a block
    # that must be there. They say nothing of the value of either.
    gives "#{OWNER}#uncached", "[A] (?dirties: untyped) ?{ () -> A } -> A",
      by: ["#{OWNER}#uncached", "#{POOL}#disable_query_cache"], calls: ["#{POOL}#disable_query_cache"], kept_names: ["connection_pool"]
    gives "#{OWNER}#cache", "[A] () ?{ () -> A } -> A",
      by: ["#{OWNER}#cache", "#{POOL}#enable_query_cache"], calls: ["#{POOL}#enable_query_cache"], kept_names: ["connection_pool"]

    # Whether each call gave the very value of its block and ran it once
    # with no argument.
    SEEN = %w[uncached cache].to_h { |name| [name, { "a value" => "same", "nil" => "same", "false" => "same", "with no connection" => "same" }] }.freeze

    def self.write(page)
      page.observed(given: SEEN)
      nil
    end

    def self.certify(lean, report, _signatures)
      given = report.fetch("observations").fetch("given")
      SEEN.each do |method, calls|
        rows = calls.keys.map { |call| lean.tuple(call != "with no connection", lean.tag(given.fetch(method).fetch(call) == "same" ? "same" : "other")) }
        lean.decide "agrees", lean.list(rows), about: "#{method} gave what its block gave, with a connection and with none."
      end
    end

    def self.examples(_probe, _report) = nil
  end
end
