# frozen_string_literal: true
# DATABASE_URL names the database in production, and the app has an adapter of its own.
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
    "app/models/held_probe.rb" => <<~'RUBY',
      class HeldProbe < ApplicationRecord
        self.table_name = "orders"

        def self.swap
          nil
        end

        def self.held = connection
      end
    RUBY
    "config/database.yml" => <<~'RUBY'
      development:
        adapter: sqlite3
        database: db/development.sqlite3
      production:
        adapter: sqlite3
        database: db/production.sqlite3
    RUBY
  }
}.freeze
CASES = [
  ["connections, database url", nil, "7", "HeldProbe.held"]
].freeze
