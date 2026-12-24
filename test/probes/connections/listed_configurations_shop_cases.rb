# frozen_string_literal: true
# Active Record takes an Array of configurations as it is, so one may be an object of the app's own.
# [name, nil, run-time value, target]
SHOP = {
  "config" => "Sigfactory.infer_types = true\n",
  "write" => {
    "app/models/held_probe.rb" => <<~'RUBY'
      class HeldProbe < ApplicationRecord
        self.table_name = "orders"
        def self.move(given)
          ActiveRecord::Base.configurations = [given]
          ActiveRecord::Base.establish_connection(:primary)
        end

        def self.held = connection

        def self.leased = lease_connection
      end
    RUBY
  }
}.freeze
CASES = [
  ["connection, configurations of an Array", nil, "7", "HeldProbe.held"],
  ["lease_connection, configurations of an Array", nil, "7", "HeldProbe.leased"]
].freeze
