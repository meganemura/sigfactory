# frozen_string_literal: true
# The app's code adds an adapter of its own to Active Record's table and connects to it.
# [name, nil, run-time value, target]
SHOP = {
  "config" => "Sigfactory.infer_types = true\n",
  "write" => {
    "app/models/held_probe.rb" => <<~'RUBY'
      class HeldProbe < ApplicationRecord
        self.table_name = "orders"
        class Mine < ActiveRecord::ConnectionAdapters::SQLite3Adapter
        end
        
        def self.move(given)
          ActiveRecord::ConnectionAdapters.register("mine", "HeldProbe::Mine", "held_probe")
          ActiveRecord::Base.establish_connection(adapter: "mine", database: given)
        end

        def self.held = connection

        def self.leased = lease_connection
      end
    RUBY
  }
}.freeze
CASES = [
  ["connection, an adapter of the app's own", nil, "7", "HeldProbe.held"],
  ["lease_connection, an adapter of the app's own", nil, "7", "HeldProbe.leased"]
].freeze
