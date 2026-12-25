# frozen_string_literal: true

# A length of time given to an attribute of a model, and to a number of a
# library by the same name. The attribute casts it, the library keeps it.
SHOP = {
  "write" => {
    "app/models/slot.rb" => <<~RUBY,
      class Slot < ApplicationRecord
        self.table_name = "orders"
        attribute :uid, :string
        attribute :gid, :integer

        def fill(given)
          self.uid ||= given
          self.gid ||= given
        end
      end
    RUBY
    "app/services/asking.rb" => <<~RUBY
      class Asking
        def name_of
          slot = Slot.new
          slot.fill(5.minutes)
          slot.uid
        end

        def number_of
          slot = Slot.new
          slot.fill(5.minutes)
          slot.gid
        end

        def set
          one = Etc.getpwuid
          one.uid = 5.minutes
          one.uid
        end
      end
    RUBY
  }
}.freeze
CASES = [
  ["a length in a column of texts (right)", nil, "\"300\"", "Asking#name_of"],
  ["a length in a column of numbers (right)", nil, "300", "Asking#number_of"],
  ["a length in a member of a library's", nil, "Object.new", "Asking#set"]
].freeze
