# An enum with `validate:` raises for no value it does not name, so the reader
# gives back what a caller assigned, also behind a save that failed.
SHOP = {
  "write" => {
    "app/models/parcel_state.rb" => <<~RUBY
      class ParcelState < ApplicationRecord
        self.table_name = "orders"
        enum :total, { ready: 0, sent: 1 }, validate: true
        enum :status, { pending: "pending", paid: "paid" }, validate: { allow_nil: true }
        enum :note, { short: "short", long: "long" }

        def label = status
        def number = total
        def pair = status_change
        def kept = note
      end
    RUBY
  }
}.freeze

CASES = [
  ["a value it does not name", nil, '"lost"', "ParcelState#label", 'ParcelState.new(status: "lost").label'],
  ["a number it does not name", nil, "7", "ParcelState#number", "ParcelState.new(total: 7).number"],
  ["the change to it", nil, '["pending", "lost"]', "ParcelState#pair"],
  ["one that raises", nil, '"short"', "ParcelState#kept"]
].freeze
