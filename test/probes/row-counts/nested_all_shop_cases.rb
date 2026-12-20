# Signatures::Model#extended_scope? checks writes_all? only on the model,
# its app superclasses, and the modules directly listed in namespace.extends.
# A module extended onto a model that gains `all` through an included module
# (or a prepended module on its singleton class) is missed, so Coupon.count
# and Coupon.first keep their contract types even though `all` returns an
# extended relation.
# [name, nil, run-time value, target]
SHOP = {
  "write" => {
    "app/models/override_count.rb" => <<~RUBY,
      module OverrideCount
        def count(*) = "not-an-int"
        def first(*) = "not-an-order"
      end
    RUBY
    "app/models/inner_all.rb" => <<~RUBY,
      module InnerAll
        def all = super.extending(OverrideCount)
      end
    RUBY
    "app/models/outer_all.rb" => <<~RUBY
      module OuterAll
        include InnerAll
      end
    RUBY
  },
  "insert" => [
    ["app/models/coupon.rb", "  # A class-level switch", <<~RUBY.gsub(/^(?=.)/, "  ")]
      extend OuterAll

      def self.nested_count = count
      def self.nested_first = first

    RUBY
  ]
}.freeze
CASES = [
  ["NA1 nested include all count", nil, "\"not-an-int\"", "Coupon.nested_count"],
  ["NA2 nested include all first", nil, "\"not-an-order\"", "Coupon.nested_first"]
].freeze
