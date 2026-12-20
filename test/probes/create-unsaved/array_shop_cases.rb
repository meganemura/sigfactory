# Passing an Array of attribute hashes (including []) to first_or_create,
# first_or_create!, first_or_initialize, create, create!, new, or build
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
      def self.fa5(attrs) = new(attrs)
      def self.fa6(attrs) = where(code: "none").build(attrs)

    RUBY
  ]
}.freeze
CASES = [
  ["fa0 first_or_create array", nil, "[]", "Coupon.fa0"],
  ["fa1 first_or_create! array", nil, "[]", "Coupon.fa1"],
  ["fa2 first_or_initialize array", nil, "[]", "Coupon.fa2"],
  ["fa3 create array", nil, "[]", "Coupon.fa3"],
  ["fa4 create! array", nil, "[]", "Coupon.fa4"],
  ["fa5 new array", nil, "[]", "Coupon.fa5"],
  ["fa6 build array", nil, "[]", "Coupon.fa6"]
].freeze
