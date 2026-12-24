# frozen_string_literal: true
# A string of code connects to a database of the app's own adapter.
# [name, nil, run-time value, target]
SHOP = {
  "config" => "Sigfactory.infer_types = true\n",
  "write" => {
    "lib/legacy_adapter.rb" => <<~'RUBY',
      class LegacyAdapter < ActiveRecord::ConnectionAdapters::AbstractAdapter
        def clean! = nil
      end
    RUBY
    "config/initializers/legacy.rb" => <<~'RUBY',
      ActiveRecord::ConnectionAdapters.register("legacy", "LegacyAdapter", Rails.root.join("lib/legacy_adapter.rb").to_s)
    RUBY
    "app/models/held_probe.rb" => <<~'RUBY'
      class HeldProbe < ApplicationRecord
        self.table_name = "orders"

        def self.swap
          instance_eval('establish_connection({ adapter: "legacy", database: "x" })')
        end

        def self.held = connection
      end
    RUBY
  }
}.freeze
CASES = [
  ["connections, string of code", nil, "7", "HeldProbe.held"]
].freeze
