# frozen_string_literal: true

# A model's interface gives the methods of the concerns that the model
# includes, so that one concern can call another's, with the type the
# concern's own def has. Each case makes the value of such a call another
# than the concern's def gives: a second def of the name, a def that comes
# between, or a record whose row is not written yet. The value of each case
# is what the booted shop gives.
SHOP = {
  "write" => {
    "app/models/gift/shelved.rb" => <<~RUBY,
      module Gift::Shelved
        extend ActiveSupport::Concern

        def shelf = "a"
        def row = "b"
        def place = "c"
        def corner = "d"
        def side = "e"
        def floor = "f"
        def number = id
        def lamp = "g"
        def door = "h"
        def wall = "i"
      end
    RUBY
    "app/models/gift/walled.rb" => <<~RUBY,
      module Gift::Walled
        def row = nil
        def wall = super && nil
      end
    RUBY
    "app/models/gift/fronted.rb" => <<~RUBY,
      module Gift::Fronted
        def corner = nil
      end
    RUBY
    "app/models/gift/shown.rb" => <<~RUBY,
      module Gift::Shown
        extend ActiveSupport::Concern

        included do
          def lamp = nil
        end

        def shown_shelf = shelf
        def shown_row = row
        def shown_place = place
        def shown_corner = corner
        def shown_side = side
        def shown_floor = floor
        def shown_number = number
        def shown_lamp = lamp
        def shown_door = door
        def shown_wall = wall
      end
    RUBY
    "app/models/gift.rb" => <<~RUBY,
      class Gift < ApplicationRecord
        self.table_name = "coupons"
        include Gift::Shelved
        include Gift::Walled
        include Gift::Shown
        prepend Gift::Fronted
        def place = nil
        define_method(:door) { nil }
      end
    RUBY
    "app/models/big_gift.rb" => <<~RUBY,
      class BigGift < Gift
        def side = nil
      end
    RUBY
    "app/models/gift_desk.rb" => <<~RUBY
      class GiftDesk
        def shelf = Gift.find(1).shown_shelf
        def shelf_of_one = Gift.find(1).shelf
        def row = Gift.find(1).shown_row
        def row_of_one = Gift.find(1).row
        def place = Gift.find(1).shown_place
        def corner = Gift.find(1).shown_corner
        def side = BigGift.find(1).shown_side
        def floor
          gift = Gift.find(1)
          def gift.floor = nil
          gift.shown_floor
        end
        def number = Gift.new.shown_number
        def number_of_one = Gift.new.number
        def lamp = Gift.find(1).shown_lamp
        def door = Gift.find(1).shown_door
        def wall = Gift.find(1).shown_wall
      end
    RUBY
  }
}.freeze
CASES = [
  ["a def of one concern that another calls", nil, "\"a\"", "GiftDesk#shelf"],
  ["a def of a concern on the model", nil, "\"a\"", "GiftDesk#shelf_of_one"],
  ["a def that two of the modules have", nil, "nil", "GiftDesk#row"],
  ["a def that two of the modules have, on the model", nil, "nil", "GiftDesk#row_of_one"],
  ["a def that the model has too", nil, "nil", "GiftDesk#place"],
  ["a def that a prepended module has too", nil, "nil", "GiftDesk#corner"],
  ["a def that a subclass has too", nil, "nil", "GiftDesk#side"],
  ["a def that one object has too", nil, "nil", "GiftDesk#floor"],
  ["a def that reads the id of a new record", nil, "nil", "GiftDesk#number"],
  ["a def that reads the id of a new record, on the model", nil, "nil", "GiftDesk#number_of_one"],
  ["a def that an included block has too", nil, "nil", "GiftDesk#lamp"],
  ["a def that define_method makes again", nil, "nil", "GiftDesk#door"],
  ["a def whose module above calls super", nil, "nil", "GiftDesk#wall"]
].freeze
