# frozen_string_literal: true
# The app's code gives the one pool of a class a method of its own.
# [name, nil, run-time value, target]
SHOP = {
  "config" => "Sigfactory.infer_types = true\n",
  "write" => {
    "app/models/held_probe.rb" => <<~'RUBY'
      class HeldProbe < ApplicationRecord
        self.table_name = "orders"
        def self.swap
          pool = connection_pool
          def pool.lease_connection = 7
          def pool.active_connection = 7
        end

        def self.held = connection

        def self.leased = lease_connection
      end
    RUBY
  }
}.freeze
CASES = [
  ["connection, pool method", nil, "7", "HeldProbe.held"],
  ["lease_connection, pool method", nil, "7", "HeldProbe.leased"]
].freeze
