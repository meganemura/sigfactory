# frozen_string_literal: true

# Runs blocks in uncached and cache on a model of its own, with a database
# in memory and with no connection at all, and hands the contract whether
# each call gave the value of its block. It loads no application.

require_relative "../../../conformance"

Contracts::Conformance.run("query_cache_blocks", application: false, plan: :required) do |check|
  require "active_record"

  check.holds("uncached and cache of a model class are the ones of the query cache") do
    %i[uncached cache].all? { ActiveRecord::Base.method(_1).owner == ActiveRecord::QueryCache::ClassMethods }
  end
  same = lambda do |klass, name, value|
    given = []
    result = klass.public_send(name) { |*arguments| given << arguments; value }
    result.equal?(value) && given == [[]] ? "same" : "other"
  end

  seen = check.observing do
    # With no configuration, the class yields itself.
    check.holds("there is no connection yet") { !ActiveRecord::Base.connected? && ActiveRecord::Base.configurations.empty? }
    alone = %i[uncached cache].to_h { [_1.to_s, same.(ActiveRecord::Base, _1, Object.new)] }

    ActiveRecord::Base.establish_connection(adapter: "sqlite3", database: ":memory:")
    ActiveRecord::Base.with_connection { |connection| connection.select_value("SELECT 1") }
    check.holds("the class has a connection now") { ActiveRecord::Base.connected? }
    pool = ActiveRecord::Base.connection_pool
    check.holds("the block of uncached runs with the cache off, and the one of cache with it on") do
      [ActiveRecord::Base.cache { [pool.query_cache_enabled, ActiveRecord::Base.uncached { pool.query_cache_enabled }] }, pool.query_cache_enabled] == [[true, false], false]
    end
    check.holds("uncached takes dirties:") { ActiveRecord::Base.uncached(dirties: false) { 1 } == 1 }
    %i[uncached cache].to_h do |name|
      [name.to_s, { "a value" => same.(ActiveRecord::Base, name, Object.new), "nil" => same.(ActiveRecord::Base, name, nil), "false" => same.(ActiveRecord::Base, name, false), "with no connection" => alone.fetch(name.to_s) }]
    end
  end
  check.saw(given: seen)
end
