# frozen_string_literal: true
# A model answers connection itself.
# [name, nil, run-time value, target]
SHOP = {
  "config" => "Sigfactory.infer_types = true\n",
  "write" => {
    "app/models/held_probe.rb" => <<~'RUBY'
      class HeldProbe < ApplicationRecord
        self.table_name = "orders"
        def self.connection = 7

        def self.lease_connection = 7

        def self.held = connection

        def self.leased = lease_connection
      end
    RUBY
  }
}.freeze
CASES = [
  ["connection, own reader", nil, "7", "HeldProbe.held"],
  ["lease_connection, own reader", nil, "7", "HeldProbe.leased"]
].freeze
