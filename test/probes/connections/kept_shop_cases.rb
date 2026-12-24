# frozen_string_literal: true
# The connection of a class is an object of the adapter class that every configuration names.
# [name, nil, run-time value, target]
SHOP = {
  "config" => "Sigfactory.infer_types = true\n",
  "write" => {
    "app/models/held_probe.rb" => <<~'RUBY',
      class HeldProbe < ApplicationRecord
        self.table_name = "orders"

        def self.held = connection

        def self.leased = lease_connection
      end
    RUBY
    "app/services/teller.rb" => <<~'RUBY'
      class Teller
        def self.held = Order.connection

        def own = ActiveRecord::Base.lease_connection
      end
    RUBY
  }
}.freeze
CASES = [
  ["connection, kept", nil, "Instance[%w[ActiveRecord::ConnectionAdapters::SQLite3Adapter ActiveRecord::ConnectionAdapters::AbstractAdapter Object]]", "HeldProbe.held"],
  ["lease_connection, kept", nil, "Instance[%w[ActiveRecord::ConnectionAdapters::SQLite3Adapter ActiveRecord::ConnectionAdapters::AbstractAdapter Object]]", "HeldProbe.leased"],
  ["the connection of another model, kept", nil, "Instance[%w[ActiveRecord::ConnectionAdapters::SQLite3Adapter ActiveRecord::ConnectionAdapters::AbstractAdapter Object]]", "Teller.held"],
  ["connection on an instance's class, kept", nil, "Instance[%w[ActiveRecord::ConnectionAdapters::SQLite3Adapter ActiveRecord::ConnectionAdapters::AbstractAdapter Object]]", "Teller#own"]
].freeze
