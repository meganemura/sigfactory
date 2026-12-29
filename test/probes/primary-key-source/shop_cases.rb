# Ticket uses a string key beside a physical integer id. After reload
# and a key change, Rails reads the new number and remembers the old one.
SHOP = {
  "write" => {
    "app/models/ticket.rb" => <<~RUBY
      class Ticket < ApplicationRecord
        self.table_name = "tracking_shipments"
        self.primary_key = "number"

        def visible = id
        def previous = id_was
        def stored = id_in_database
        def printed = number
        def ordinary = Coupon.first!.id
      end
    RUBY
  }
}.freeze
CASES = [
  ["key reader", nil, '"xyz"', "Ticket#visible"],
  ["key before change", nil, '"abc"', "Ticket#previous"],
  ["stored key", nil, '"abc"', "Ticket#stored"],
  ["number reader", nil, '"xyz"', "Ticket#printed"],
  ["ordinary id", nil, "1", "Ticket#ordinary"]
].freeze
