# Ticket uses a string key beside a physical integer id. After reload
# and a key change, Rails reads the new number and remembers the old one.
SHOP = {
  "write" => {
    "app/models/ticket.rb" => <<~RUBY
      class Ticket < ApplicationRecord
        self.table_name = "tracking_shipments"
        self.primary_key = "number"
      end
    RUBY
  }
}.freeze
CASES = [
  ["key reader", nil, '"xyz"', "Ticket#id"],
  ["key before change", nil, '"abc"', "Ticket#id_was"],
  ["stored key", nil, '"abc"', "Ticket#id_in_database"],
  ["number reader", nil, '"xyz"', "Ticket#number"],
  ["ordinary id", nil, "1", "Coupon#id"]
].freeze
