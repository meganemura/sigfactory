# frozen_string_literal: true

# A def of the app typed as the code of a saved record, called on a record
# whose row is not written yet: what gives the id gives nil there. The def
# may stand in the model or in a module it includes, and may read the id
# through another def. The value of each case is what the booted shop gives.
SHOP = {
  "write" => {
    "app/models/concerns/numbered.rb" => <<~RUBY,
      module Numbered
        def shelf_number = id
      end
    RUBY
    "app/models/gift.rb" => <<~RUBY,
      class Gift < ApplicationRecord
        self.table_name = "coupons"
        include Numbered
        def plain = id
        def through = plain
        def listed(more = nil) = [id, more].first
      end
    RUBY
    "app/models/gift_desk.rb" => <<~RUBY
      class GiftDesk
        def plain = Gift.new.plain
        def through = Gift.new.through
        def of_a_module = Gift.new.shelf_number
        def listed = Gift.new.listed
        def given = Gift.new.tap { _1.percent = 5 }.plain
        def saved = Gift.find(1).plain
        def title = "desk"
      end
    RUBY
  }
}.freeze
CASES = [
  ["a def of the model", nil, "nil", "GiftDesk#plain"],
  ["a def that calls another", nil, "nil", "GiftDesk#through"],
  ["a def of a module", nil, "nil", "GiftDesk#of_a_module"],
  ["a def that keeps the id in a list", nil, "nil", "GiftDesk#listed"],
  ["a def on a new record that passed through tap", nil, "nil", "GiftDesk#given"],
  ["a def of the model on a saved record", nil, "1", "GiftDesk#saved"],
  ["a method that reads no record keeps its type", nil, "\"desk\"", "GiftDesk#title"]
].freeze
