# frozen_string_literal: true

# The contract of the connection a class of Active Record holds: an object
# of the adapter class its database configuration names, where the booted
# app names one. README.md beside this file says what it stands on.
#
# Boundary: this file names the methods and their bodies, and nothing of
# the application. It loads no gem; model_connections_conformance.rb
# leases connections on a database of its own.

require_relative "../../../contract"

module Contracts
  class ModelConnections < Contract
    about "The connection and the lease_connection of an Active Record class are an object of the adapter class of the app's database, " \
      "where every database configuration names one adapter."

    stands_on "activerecord",
      "lib/active_record/connection_handling.rb" => [
        "ActiveRecord::ConnectionHandling#connection: pool.lease_connection",
        "ActiveRecord::ConnectionHandling#connection: pool.active_connection",
        "ActiveRecord::ConnectionHandling#lease_connection: connection_pool.lease_connection",
        "ActiveRecord::ConnectionHandling#connection_pool: connection_handler.retrieve_connection_pool(connection_specification_name, role: current_role, shard: current_shard, strict: true)"
      ],
      "lib/active_record/connection_adapters/abstract/connection_handler.rb" => [
        "ActiveRecord::ConnectionAdapters::ConnectionHandler#retrieve_connection_pool: pool = pool_manager&.get_pool_config(role, shard)&.pool",
        "ActiveRecord::ConnectionAdapters::ConnectionHandler#retrieve_connection_pool: if strict && !pool"
      ],
      "lib/active_record/connection_adapters/abstract/connection_pool.rb" => [
        "ActiveRecord::ConnectionAdapters::ConnectionPool#lease_connection: lease.connection ||= checkout",
        "ActiveRecord::ConnectionAdapters::ConnectionPool#permanent_lease?: connection_lease.sticky.nil?",
        "ActiveRecord::ConnectionAdapters::ConnectionPool#active_connection?: connection_lease.connection",
        "ActiveRecord::ConnectionAdapters::ConnectionPool#with_connection: yield lease.connection = checkout",
        "ActiveRecord::ConnectionAdapters::ConnectionPool::Lease#release: @sticky = nil",
        "ActiveRecord::ConnectionAdapters::ConnectionPool::Lease#clear: @sticky = nil",
        "ActiveRecord::ConnectionAdapters::ConnectionPool#checkout: return checkout_and_verify(acquire_connection(checkout_timeout)) unless @pinned_connection",
        "ActiveRecord::ConnectionAdapters::ConnectionPool#acquire_connection: @available.poll(checkout_timeout)",
        "ActiveRecord::ConnectionAdapters::ConnectionPool#checkout_new_connection: new_connection",
        "ActiveRecord::ConnectionAdapters::ConnectionPool#new_connection: connection = db_config.new_connection"
      ],
      # The query cache's module sits ahead of the pool, and gives the
      # connection it was handed whatever the pool's own gives.
      "lib/active_record/connection_adapters/abstract/query_cache.rb" => [
        "ActiveRecord::ConnectionAdapters::QueryCache::ConnectionPoolConfiguration#checkout_and_verify: connection"
      ],
      "lib/active_record/database_configurations/database_config.rb" => [
        "ActiveRecord::DatabaseConfigurations::DatabaseConfig#adapter_class: @adapter_class ||= ActiveRecord::ConnectionAdapters.resolve(adapter)",
        "ActiveRecord::DatabaseConfigurations::DatabaseConfig#new_connection: adapter_class.new(configuration_hash)"
      ]
    # Rails 8.2 fills a lease in a method of its own, which asks for the
    # lease again where the pool was cleared while the thread waited.
    stands_on "activerecord", {
      "lib/active_record/connection_adapters/abstract/connection_pool.rb" => ["ActiveRecord::ConnectionAdapters::ConnectionPool#checkout_lease: lease.connection = connection"]
    }, part: :leases
    at_run_time "the adapter of a class's connection", guarded: "the booted app reads the adapter class of every database configuration of every " \
      "environment and of every pool it opened, and fills the type only where all of them are one class, the lock of the app holds the driver's gem of that adapter alone and nothing adds to Active Record's table of adapters, " \
      "so that no other configuration, as DATABASE_URL in production, can name another, and no file of the app gives it another handler of connections or a configuration that is an object of its own " \
      "(the connection_adapter values)"
    at_run_time "the connections a pool holds", free: "a pool keeps the connections it made, each with new_connection"
    at_run_time "the lease of a thread", guarded: "a lease with a mark holds a connection but in a block of with_connection(prevent_permanent_checkout: true) that gave it back, " \
      "and no file of the app writes that keyword or names the lease (the connection_adapter values)"
    at_run_time "the configurations after the boot", assumed: "no gem connects a class to a database with another adapter than the app's configurations name, and no code replaces the object of a pool under a name that no text shows"
    observed_by "model_connections_conformance"

    CONNECTION = "() -> ::%{connection}"
    LEASED = ["ActiveRecord::ConnectionHandling#connection_pool",
      *%w[ConnectionHandler#retrieve_connection_pool ConnectionPool#lease_connection ConnectionPool#checkout_lease ConnectionPool#checkout QueryCache::ConnectionPoolConfiguration#checkout_and_verify
        ConnectionPool#acquire_connection ConnectionPool#checkout_new_connection ConnectionPool#new_connection]
        .map { "ActiveRecord::ConnectionAdapters::#{_1}" },
      "ActiveRecord::DatabaseConfigurations::DatabaseConfig#new_connection", "ActiveRecord::DatabaseConfigurations::DatabaseConfig#adapter_class"].freeze
    # connection gives a lease made earlier where the thread holds one that
    # is not permanent, which with_connection sets with its connection.
    HELD = %w[ConnectionPool#permanent_lease? ConnectionPool#active_connection? ConnectionPool#with_connection ConnectionPool::Lease#release
      ConnectionPool::Lease#clear].map { "ActiveRecord::ConnectionAdapters::#{_1}" }.freeze
    # The app's code can define any of them on the one object of a pool, or
    # put a new of its own on the adapter class, so the type is closed over
    # them.
    # Only Rails 8.2 has checkout_lease, so no app before it answers for
    # the name: a def of it anywhere counts.
    IN_82 = ["ActiveRecord::ConnectionAdapters::ConnectionPool#checkout_lease"].freeze
    CLOSED = { closed: true, kept_names: %w[checkout_lease], makes: ["ActiveRecord::ConnectionAdapters::AbstractAdapter"], library_value: true, expands: "connection_adapter" }.freeze
    gives "ActiveRecord::ConnectionHandling#connection", CONNECTION, by: ["ActiveRecord::ConnectionHandling#connection", *LEASED, *HELD], calls: [*LEASED, *HELD] - IN_82, **CLOSED
    gives "ActiveRecord::ConnectionHandling#lease_connection", CONNECTION, by: ["ActiveRecord::ConnectionHandling#lease_connection", *LEASED], calls: LEASED - IN_82, **CLOSED

    # The class of the connection each way of asking gave, on SQLite3, and
    # whether each asked twice gave one object.
    ADAPTER = "ActiveRecord::ConnectionAdapters::SQLite3Adapter"
    SEEN = { classes: %w[connection lease_connection within within_prevented pinned].to_h { [_1, ADAPTER] } }.freeze

    def self.write(page)
      page.observed(**SEEN)
      nil
    end

    # Lean runs the ways of asking on its model of a thread's lease: each
    # finds a connection.
    def self.certify(lean, report, _signatures)
      seen = report.fetch("observations").fetch("classes")
      raise "a connection of another class" unless seen.values.uniq == [ADAPTER]
      steps = { "connection" => "[]", "lease_connection" => "[.lease]", "within" => "[.enter false]", "within_prevented" => "[.enter true]", "pinned" => "[.lease, .enter true]" }
      lean.decide "agrees", lean.list(seen.keys.map { steps.fetch(_1) }), about: "Each way of asking the conformance ran finds a connection in the model."
    end

    def self.examples(_probe, _report) = nil
  end
end
