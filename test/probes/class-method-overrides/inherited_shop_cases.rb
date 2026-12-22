# The same class methods as own_shop_cases.rb, defined on the class every
# model of the app inherits from. The values are what Active Record 8.1
# gives at run time.
# [name, nil, run-time value, target]
SHOP = {
  "write" => {
    "app/models/application_record.rb" => <<~RUBY
      class ApplicationRecord < ActiveRecord::Base
        self.abstract_class = true
        def self.first(*, **) = :odd
        def self.last(*, **) = :odd
        def self.take(*, **) = :odd
        def self.find(*, **) = :odd
        def self.where(*, **) = :odd
        def self.limit(*, **) = :odd
        def self.count(*, **) = :odd
        def self.any?(*, **) = :odd
      end
    RUBY
  },
  "insert" => [
    ["app/models/customer.rb", "  normalizes :email", <<~RUBY.gsub(/^(?=.)/, "  ")]
      def m0 = Coupon.first
      def m1 = Coupon.last
      def m2 = Coupon.take
      def m3 = Coupon.find(1)
      def m4 = Coupon.where(id: 1)
      def m5 = Coupon.limit(1)
      def m6 = Coupon.count
      def m7 = Coupon.any?

    RUBY
  ]
}.freeze
CASES = [
  ["inherited first", nil, ":odd", "Customer#m0"],
  ["inherited last", nil, ":odd", "Customer#m1"],
  ["inherited take", nil, ":odd", "Customer#m2"],
  ["inherited find", nil, ":odd", "Customer#m3"],
  ["inherited where", nil, ":odd", "Customer#m4"],
  ["inherited limit", nil, ":odd", "Customer#m5"],
  ["inherited count", nil, ":odd", "Customer#m6"],
  ["inherited any?", nil, ":odd", "Customer#m7"]
].freeze
