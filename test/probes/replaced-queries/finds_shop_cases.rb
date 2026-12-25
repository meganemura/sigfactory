# frozen_string_literal: true

# A module that is put before a relation's own methods, and answers the one
# that `find` runs. The type of a query stands on Active Record's bodies.
SHOP = {
  "write" => {
    "config/initializers/finds.rb" => "module Finds\n  def find_with_ids(*ids) = ids == [7] ? :none : super\nend\nActiveRecord::Relation.prepend(Finds)\n",
    "app/services/asking.rb" => <<~RUBY
      class Asking
        def by_relation = Coupon.all.find(7)
        def by_class = Coupon.find(7)
        def by_scope = Coupon.all.scoping { Coupon.find(7) }
      end
    RUBY
  }
}.freeze
CASES = [
  ["a relation's find", nil, ":none", "Asking#by_relation"],
  ["a class's find", nil, ":none", "Asking#by_class"],
  ["a find in a scope", nil, ":none", "Asking#by_scope"]
].freeze
