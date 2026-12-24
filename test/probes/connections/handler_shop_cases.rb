# frozen_string_literal: true
# The app's code gives Active Record another handler of connections.
# [name, nil, run-time value, target]
SHOP = {
  "config" => "Sigfactory.infer_types = true\n",
  "write" => {
    "app/models/held_probe.rb" => <<~'RUBY'
      class HeldProbe < ApplicationRecord
        self.table_name = "orders"
        def self.move(given) = ActiveRecord::Base.connection_handler = given

        def self.held = connection

        def self.leased = lease_connection
      end
    RUBY
  }
}.freeze
CASES = [
  ["connection, handler", nil, "7", "HeldProbe.held"],
  ["lease_connection, handler", nil, "7", "HeldProbe.leased"]
].freeze
