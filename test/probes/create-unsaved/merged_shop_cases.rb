# Active Record gives a list of records where it is given an Array, and
# `attrs.merge(code: "a")` is none for a Hash or for Rails' own parameters. An
# object of the app's own may answer `merge` with an Array.
# [name, nil, run-time value, target]
SHOP = {
  "insert" => [
    ["app/models/coupon.rb", "  # A class-level switch", <<~RUBY.gsub(/^(?=.)/, "  ")]
      class Rows
        def merge(more) = [more]
      end
      def self.ga0(attrs) = create(attrs.merge(code: "a"))
      def self.ga1(attrs) = where(code: "none").build(attrs.merge({ code: "a" }))

    RUBY
  ]
}.freeze
CASES = [
  ["ga0 create", nil, "::Coupon::Rows.new", "Coupon.ga0"],
  ["ga1 build on a relation", nil, "::Coupon::Rows.new", "Coupon.ga1"]
].freeze
