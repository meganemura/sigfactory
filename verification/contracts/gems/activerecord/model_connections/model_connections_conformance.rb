# frozen_string_literal: true

# Asks a class of Active Record for its connection each way the contract
# types, on a database of its own in memory: with a lease that stays, inside
# with_connection, inside one that prevents a permanent checkout, and with a
# connection pinned to the pool.

require_relative "../../../conformance"

Contracts::Conformance.run("model_connections", database: :memory, plan: :required) do |check|
  base = ActiveRecord::Base
  root = Gem.loaded_specs.fetch("activerecord").full_gem_path
  %i[connection lease_connection].each do |name|
    check.holds("a class answers #{name} with ConnectionHandling of the locked file") do
      method = base.method(name)
      method.owner == ActiveRecord::ConnectionHandling && method.source_location&.first == File.join(root, "lib/active_record/connection_handling.rb")
    end
  end

  classes = check.observing do
    pool = base.connection_pool
    leased = base.lease_connection
    check.holds("connection gives the leased connection") { base.connection.equal?(leased) }
    seen = { "connection" => base.connection, "lease_connection" => leased }
    seen["within"] = base.with_connection { base.connection }
    seen["within_prevented"] = base.with_connection(prevent_permanent_checkout: true) { base.connection }
    pool.pin_connection!(true)
    begin
      seen["pinned"] = base.with_connection(prevent_permanent_checkout: true) { base.connection }
    ensure
      pool.unpin_connection!
    end
    seen.transform_values { _1.class.name }
  end
  check.saw(classes:)
end
