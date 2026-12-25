# frozen_string_literal: true

# A model's class gives something else for each row that a query reads: one by a
# module that it takes when the app starts, one by a method of its own.
SHOP = {
  "write" => {
    "config/initializers/sevens.rb" => "module Sevens\n  def instantiate_instance_of(*) = :seven\nend\nRails.application.config.to_prepare do\n  Order.extend(Sevens)\n  Coupon.define_singleton_method(:instantiate) { |*| :seven }\nend\n",
    "app/services/asking.rb" => <<~RUBY
      class Asking
        def orders = Order.where(id: 1).to_a
        def coupon = Coupon.all.first
        def customer = Customer.all.first
      end
    RUBY
  }
}.freeze
CASES = [
  ["a module that makes a model's records", nil, "[:seven]", "Asking#orders"],
  ["a method of the model's class that makes its records", nil, ":seven", "Asking#coupon"],
  ["a model that is left alone (right)", nil, "nil", "Asking#customer"]
].freeze
