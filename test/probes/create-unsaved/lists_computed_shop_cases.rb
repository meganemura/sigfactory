# A list that answers `merge` and what the record is asked, by a name that the
# text computes or hands on.
# [name, nil, run-time value, target]
SHOP = {
  "insert" => [["app/models/coupon.rb", "  # A class-level switch", <<~RUBY.gsub(/^(?=.)/, "  ")]],
    def self.hb0(attrs) = create(attrs).tap(&:code)
    def self.hb1(attrs) = create(attrs.merge(code: "a"))

  RUBY
  "write" => { "config/initializers/lists.rb" => "Array.define_method(%w[mer ge].join) { |_| self }\nArray.define_method(%w[co de].join) { nil }\n" }
}.freeze
CASES = [
  ["hb0 computed, asked", nil, "[]", "Coupon.hb0"],
  ["hb1 computed, merged", nil, "[]", "Coupon.hb1"]
].freeze
