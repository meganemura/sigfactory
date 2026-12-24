# frozen_string_literal: true
# The app's code defines checkout on the class of every pool.
# [name, nil, run-time value, target]
SHOP = {
  "config" => "Sigfactory.infer_types = true\n",
  "write" => {
    "app/models/held_probe.rb" => <<~'RUBY'
      class HeldProbe < ApplicationRecord
        self.table_name = "orders"
        def self.swap
          ActiveRecord::ConnectionAdapters::ConnectionPool.class_eval do
            def checkout(*) = 7
          end
        end

        def self.held = connection

        def self.leased = lease_connection
      end
    RUBY
  }
}.freeze
CASES = [
  ["connection, pool checkout", nil, "7", "HeldProbe.held"],
  ["lease_connection, pool checkout", nil, "7", "HeldProbe.leased"]
].freeze
