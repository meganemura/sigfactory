# frozen_string_literal: true
# The app's code gives Active Record other configurations.
# [name, nil, run-time value, target]
SHOP = {
  "config" => "Sigfactory.infer_types = true\n",
  "write" => {
    "app/models/held_probe.rb" => <<~'RUBY'
      class HeldProbe < ApplicationRecord
        self.table_name = "orders"
        def self.move(given)
          ActiveRecord::Base.configurations = given
          ActiveRecord::Base.establish_connection(:primary)
        end

        def self.held = connection

        def self.leased = lease_connection
      end
    RUBY
  }
}.freeze
CASES = [
  ["connection, other configurations", nil, "7", "HeldProbe.held"],
  ["lease_connection, other configurations", nil, "7", "HeldProbe.leased"]
].freeze
