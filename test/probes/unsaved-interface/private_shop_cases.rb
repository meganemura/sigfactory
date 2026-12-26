# frozen_string_literal: true

# A private method of a module that a model includes, whose result can be the
# record. RBS::Test asks the record that `new` gives to answer each method of
# the unsaved record's interface in public, so the interface leaves a private
# one out. The record that such a method gives still reads its id as nil.
SHOP = {
  "write" => {
    "app/models/concerns/steps.rb" => <<~RUBY,
      module Steps
        def next_number = following.id

        private
          def me = self
          def following = self.class.new
      end
    RUBY
    "app/models/gift.rb" => <<~RUBY
      class Gift < ApplicationRecord
        self.table_name = "coupons"
        include Steps
      end
    RUBY
  }
}.freeze
CASES = [
  ["the id of a new record a private method makes", nil, "nil", "Steps#next_number"]
].freeze
