# frozen_string_literal: true
# The app's code connects to a database that is no configuration by its name.
# The bundle holds one database driver, so every connection is of its adapter.
# [name, nil, run-time value, target]
SHOP = {
  "config" => "Sigfactory.infer_types = true\n",
  "write" => {
    "app/models/held_probe.rb" => <<~'RUBY'
      class HeldProbe < ApplicationRecord
        self.table_name = "orders"
        def self.move(url) = ActiveRecord::Base.establish_connection(url)

        def self.held = connection

        def self.leased = lease_connection
      end
    RUBY
  }
}.freeze
CASES = [
  ["connection, another database", nil, "Instance[%w[ActiveRecord::ConnectionAdapters::SQLite3Adapter ActiveRecord::ConnectionAdapters::AbstractAdapter Object]]", "HeldProbe.held"],
  ["lease_connection, another database", nil, "Instance[%w[ActiveRecord::ConnectionAdapters::SQLite3Adapter ActiveRecord::ConnectionAdapters::AbstractAdapter Object]]", "HeldProbe.leased"]
].freeze
