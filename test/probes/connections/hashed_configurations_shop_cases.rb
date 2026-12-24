# frozen_string_literal: true
# The app's code gives other configurations as a Hash, and gives the ones from before back.
# The bundle holds one database driver, so every connection is of its adapter.
# [name, nil, run-time value, target]
SHOP = {
  "config" => "Sigfactory.infer_types = true\n",
  "write" => {
    "app/models/held_probe.rb" => <<~'RUBY'
      class HeldProbe < ApplicationRecord
        self.table_name = "orders"
        def self.move(given)
          @kept_before = ActiveRecord::Base.configurations
          ActiveRecord::Base.configurations = { "test" => { "primary" => given } }
          ActiveRecord::Base.establish_connection(:primary)
          yield
        ensure
          ActiveRecord::Base.configurations = @kept_before
          ActiveRecord::Base.establish_connection(:primary)
        end

        def self.held = connection

        def self.leased = lease_connection
      end
    RUBY
  }
}.freeze
CASES = [
  ["connection, configurations of a Hash", nil, "Instance[%w[ActiveRecord::ConnectionAdapters::SQLite3Adapter ActiveRecord::ConnectionAdapters::AbstractAdapter Object]]", "HeldProbe.held"],
  ["lease_connection, configurations of a Hash", nil, "Instance[%w[ActiveRecord::ConnectionAdapters::SQLite3Adapter ActiveRecord::ConnectionAdapters::AbstractAdapter Object]]", "HeldProbe.leased"]
].freeze
