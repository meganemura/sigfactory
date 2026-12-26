# frozen_string_literal: true

# As shop_cases.rb, with a module that the model prepends: its def runs in
# place of the concern's.
SHOP = {
  "write" => {
    "app/models/gift/shelved.rb" => <<~RUBY,
      module Gift::Shelved
        def corner = "d"
      end
    RUBY
    "app/models/gift/fronted.rb" => <<~RUBY,
      module Gift::Fronted
        def corner = nil
      end
    RUBY
    "app/models/gift/shown.rb" => <<~RUBY,
      module Gift::Shown
        def shown_corner = corner
      end
    RUBY
    "app/models/gift.rb" => <<~RUBY,
      class Gift < ApplicationRecord
        self.table_name = "coupons"
        include Gift::Shelved
        include Gift::Shown
        prepend Gift::Fronted
      end
    RUBY
    "app/models/gift_desk.rb" => <<~RUBY
      class GiftDesk
        def corner = Gift.find(1).shown_corner
        def corner_of_one = Gift.find(1).corner
      end
    RUBY
  }
}.freeze
CASES = [
  ["a def that a prepended module has too", nil, "nil", "GiftDesk#corner"],
  ["a def that a prepended module has too, on the model", nil, "nil", "GiftDesk#corner_of_one"]
].freeze
