# PR #317 writes `def dup: () -> (::Model & ::Model::_Unsaved)` on every model
# unless the model itself defines `dup` (own_dup). When a module included or
# prepended by the model (or an app superclass) defines `dup`, Ruby calls that
# method instead of ActiveRecord::Core#dup, so the written type does not hold.
# [name, nil, run-time value, target]
SHOP = {
  "write" => {
    "app/models/concerns/custom_dup.rb" => "module CustomDup\n  def dup = \"not-a-record\"\nend\n"
  },
  "insert" => [
    ["app/models/coupon.rb", "  # A class-level switch", <<~RUBY.gsub(/^(?=.)/, "  ")],
      include CustomDup

      def self.d0 = first!.dup

    RUBY
    ["app/models/order.rb", "  def self.recent", <<~RUBY.gsub(/^(?=.)/, "  ")]
      prepend CustomDup

      def self.d1 = first!.dup

    RUBY
  ]
}.freeze
CASES = [
  ["d0 included module overrides dup", nil, '"not-a-record"', "Coupon.d0"],
  ["d1 prepended module overrides dup", nil, '"not-a-record"', "Order.d1"]
].freeze
