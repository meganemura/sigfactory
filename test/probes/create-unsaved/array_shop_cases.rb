# Passing an Array of attribute hashes (including []) to first_or_create,
# first_or_create!, first_or_initialize, create, create!, build, or a relation's new
# returns an Array of records at run time in Active Record 8.1, even though
# the written overloads all return a single record (Coupon & Coupon::_Unsaved).
# When the argument is untyped (an ordinary Ruby parameter), the checker picks
# the single-record return type.
# [name, nil, run-time value, target]
SHOP = {
  "insert" => [
    ["app/models/coupon.rb", "  # A class-level switch", <<~RUBY.gsub(/^(?=.)/, "  ")]
      def self.fa0(attrs) = where(code: "none").first_or_create(attrs)
      def self.fa1(attrs) = where(code: "none").first_or_create!(attrs)
      def self.fa2(attrs) = where(code: "none").first_or_initialize(attrs)
      def self.fa3(attrs) = create(attrs)
      def self.fa4(attrs) = create!(attrs)
      def self.fa5(attrs) = where(code: "none").new(attrs)
      def self.fa6(attrs) = where(code: "none").build(attrs)
      def self.fb0(attrs) = create(attrs) { |coupon| coupon.code = "a" }
      def self.fb1(attrs) = create(*attrs)
      def self.fb2(attrs) = [1].map { create(attrs) }
      def self.fb3(attrs)
        made = create!(attrs)
        made
      end
      def self.fb4(attrs) = [create(attrs)].first
      def self.fb5(order, attrs) = order.line_items.create(attrs)
      def self.fb6(order, attrs) = order.line_items.build(attrs)
      def self.fb7(attrs) = attrs ? create(attrs) : new
      def self.fb8(attrs) = Coupon.unscoped.create!(attrs)
      def self.fb9(attrs) = Coupon.fb8(attrs)
      def self.fc0(attrs) = create(code: attrs)
      def self.fc1(**attrs) = create(**attrs)
      def self.fc2 = create({ "code" => "a" })
      def self.fc3(attrs) = new(attrs)
      def self.fc4(attrs) = create(attrs.merge(code: "a"))
      def self.fc5(attrs) = where(code: "none").build(attrs.with_defaults(code: "a"))
      def self.fd0(attrs, more) = create(attrs.merge(more))
      def self.fd1(attrs) = create(attrs.push(code: "a"))
      def self.fd2(attrs) = [create(attrs.merge(code: "a")), create([])].last
      def self.fd3(attrs) = create(attrs.merge(code: "a").then { [] })

    RUBY
  ]
}.freeze
MADE = "Instance[%w[Coupon ApplicationRecord ActiveRecord::Base Object Kernel BasicObject]]"
CASES = [
  ["fa0 first_or_create array", nil, "[]", "Coupon.fa0"],
  ["fa1 first_or_create! array", nil, "[]", "Coupon.fa1"],
  ["fa2 first_or_initialize array", nil, "[]", "Coupon.fa2"],
  ["fa3 create array", nil, "[]", "Coupon.fa3"],
  ["fa4 create! array", nil, "[]", "Coupon.fa4"],
  ["fa5 new array on a relation", nil, "[]", "Coupon.fa5"],
  ["fa6 build array", nil, "[]", "Coupon.fa6"],
  ["fb0 create array with a block", nil, "[]", "Coupon.fb0"],
  ["fb1 create of a splat", nil, "[]", "Coupon.fb1"],
  ["fb2 create in a block", nil, "[[]]", "Coupon.fb2"],
  ["fb3 create! kept in a local", nil, "[]", "Coupon.fb3"],
  ["fb4 create in a list", nil, "[]", "Coupon.fb4"],
  ["fb5 create on a proxy", nil, "[]", "Coupon.fb5"],
  ["fb6 build on a proxy", nil, "[]", "Coupon.fb6"],
  ["fb7 create on one way", nil, "[]", "Coupon.fb7"],
  ["fb8 create! on every row", nil, "[]", "Coupon.fb8"],
  ["fb9 through another method", nil, "[]", "Coupon.fb9"],
  ["fd0 merge of a value of no known type", nil, "all, []", "Coupon.fd0"],
  ["fd1 a list with a hash pushed", nil, "[]", "Coupon.fd1"],
  ["fd2 two on one line", nil, "{}", "Coupon.fd2"],
  ["fd3 what a merge is turned into", nil, "{}", "Coupon.fd3"],
  # Controls: what these make is one record. `new` on the class raises for an
  # Array.
  ["right, fc0 a keyword", nil, MADE, "Coupon.fc0"],
  ["right, fc1 keywords handed on", nil, MADE, "Coupon.fc1"],
  ["right, fc2 a hash", nil, MADE, "Coupon.fc2"],
  ["right, fc3 new on the class", nil, MADE, "Coupon.fc3"],
  ["right, fc4 a hash merged in", nil, MADE, "Coupon.fc4"],
  ["right, fc5 defaults", nil, MADE, "Coupon.fc5"]
].freeze
