# frozen_string_literal: true

# A class may use the name of the method Ruby supplies to find its parent.
SHOP = {
  "write" => {
    "app/models/rack_parent.rb" => "class RackParent; def label = 1; end",
    "app/models/rack_slot.rb" => <<~RUBY,
      class RackSlot < RackParent
        undef_method :label
        def self.superclass(which) = which
        def slot = 2
      end
    RUBY
    "app/models/plain_slot.rb" => "class PlainSlot < RackParent; def slot = 3; end"
  }
}.freeze
CASES = [["hidden parent method", nil, "2", "RackSlot#slot"],
         ["ordinary class", nil, "3", "PlainSlot#slot"],
         ["parent", nil, "1", "RackParent#label"]].freeze
