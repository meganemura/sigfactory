# Under SIGFACTORY_GROUPED_RELATIONS=1, `group` takes `*(... | ::String)` and
# returns `::Model::ActiveRecord_GroupedRelation`, whose `count` returns
# `::Hash[untyped, ::Integer]`. However, `group("")` (a blank String) leaves
# `group_values` empty, so Active Record 8.1 returns an Integer (0), not a Hash.
# [name, nil, run-time value, target]
SHOP = {
  "insert" => [
    ["app/models/coupon.rb", "  # A class-level switch", <<~RUBY.gsub(/^(?=.)/, "  ")]
      def self.gr1 = group("").count

    RUBY
  ]
}.freeze
CASES = [
  ["GR1 group with blank string count", nil, "0", "Coupon.gr1"]
].freeze
