# frozen_string_literal: true
# The adapter's class gets a new of the app's own after the boot.
# [name, nil, run-time value, target]
SHOP = {
  "config" => "Sigfactory.infer_types = true\n",
  "write" => {
    "app/models/held_probe.rb" => <<~'RUBY'
      class HeldProbe < ApplicationRecord
        self.table_name = "orders"
        def self.swap
          ActiveRecord::ConnectionAdapters::SQLite3Adapter.define_singleton_method(:new) { |*| 7 }
        end

        def self.held = connection

        def self.leased = lease_connection
      end
    RUBY
  }
}.freeze
CASES = [
  ["connection, adapter new", nil, "7", "HeldProbe.held"],
  ["lease_connection, adapter new", nil, "7", "HeldProbe.leased"]
].freeze
