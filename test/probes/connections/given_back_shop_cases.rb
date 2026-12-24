# frozen_string_literal: true
# A block that prevents a permanent checkout gives the connection back, and asks again.
# [name, nil, run-time value, target]
SHOP = {
  "config" => "Sigfactory.infer_types = true\n",
  "write" => {
    "app/models/held_probe.rb" => <<~'RUBY'
      class HeldProbe < ApplicationRecord
        self.table_name = "orders"
        def self.lost
          connection_pool.release_connection
          with_connection(prevent_permanent_checkout: true) do
            connection_pool.release_connection
            connection_pool.with_connection(prevent_permanent_checkout: true) { nil }
            held
          end
        end

        def self.held = connection

        def self.leased = lease_connection
      end
    RUBY
  }
}.freeze
CASES = [
  ["connection, given back", nil, "nil", "HeldProbe.held"],
  ["lease_connection, given back", nil, "nil", "HeldProbe.leased"]
].freeze
