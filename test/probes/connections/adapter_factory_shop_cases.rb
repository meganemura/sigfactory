# frozen_string_literal: true
# A module of the app's own answers new ahead of the adapter's class.
# [name, nil, run-time value, target]
SHOP = {
  "config" => "Sigfactory.infer_types = true\n",
  "write" => {
    "app/models/held_probe.rb" => <<~'RUBY'
      class HeldProbe < ApplicationRecord
        self.table_name = "orders"
        module Made
          def new(*) = 7
        end

        def self.swap = ActiveRecord::ConnectionAdapters::SQLite3Adapter.singleton_class.prepend(Made)

        def self.held = connection

        def self.leased = lease_connection
      end
    RUBY
  }
}.freeze
CASES = [
  ["connection, adapter factory", nil, "7", "HeldProbe.held"],
  ["lease_connection, adapter factory", nil, "7", "HeldProbe.leased"]
].freeze
