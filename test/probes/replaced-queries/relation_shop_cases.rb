# frozen_string_literal: true

# Every query of a model starts from what the private `relation` of its class
# gives, so a model that has its own answers every one of them.
SHOP = {
  "write" => {
    "config/initializers/sevens.rb" => "Rails.application.config.to_prepare do\n  Coupon.define_singleton_method(:relation) { [:seven] }\nend\n",
    "app/services/asking.rb" => <<~RUBY
      class Asking
        def first = Coupon.first
        def list = Coupon.all.to_a
        def customer = Customer.first
      end
    RUBY
  }
}.freeze
CASES = [
  ["the first of a model whose class gives another relation", nil, ":seven", "Asking#first"],
  ["the list of a model whose class gives another relation", nil, "[:seven]", "Asking#list"],
  ["the first of a model that is left alone (right)", nil, "nil", "Asking#customer"]
].freeze
