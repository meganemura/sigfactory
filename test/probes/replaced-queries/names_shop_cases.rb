# frozen_string_literal: true

# Modules that answer a query in place of Active Record: on one model's
# relations, on every model's class, and on a superclass of the app's.
SHOP = {
  "write" => {
    "config/initializers/queries.rb" => <<~RUBY,
      module Firsts
        def first(*) = :none
      end
      module Counts
        def exists?(*) = :none
      end
      Rails.application.config.to_prepare do
        Coupon.relation_delegate_class(ActiveRecord::Relation).prepend(Firsts)
      end
      ActiveRecord::Base.extend(Counts)
    RUBY
    "app/services/asking.rb" => <<~RUBY
      class Asking
        def one = Coupon.all.first
        def there = Coupon.exists?
        def number = Coupon.count
        def other = Order.all.first
      end
    RUBY
  }
}.freeze
CASES = [
  ["a relation's first", nil, ":none", "Asking#one"],
  ["a class's exists?", nil, ":none", "Asking#there"],
  ["a query of the replaced relation", nil, "0", "Asking#number"],
  ["another model's relation (right)", nil, "nil", "Asking#other"]
].freeze
