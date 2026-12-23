# The count of a grouped relation is a Hash, and an Integer where the group
# is blank or was taken back in place, so `group` gives an untyped value.
# The values are what Active Record 8.1 gives at run time with no rows.
# [name, nil, run-time value, target]
SHOP = {
  "insert" => [
    ["app/models/coupon.rb", "  # A class-level switch", <<~RUBY.gsub(/^(?=.)/, "  ")]
      def self.gr1 = group("").count
      def self.gr2 = group(:id).count
      def self.gr3 = group(:id).tap { _1.unscope!(:group) }.count
      def self.gr4 = group(:id).tap { _1.group_values = [] }.count

    RUBY
  ]
}.freeze
CASES = [
  ["GR1 group with blank string count", nil, "0", "Coupon.gr1"],
  ["GR2 a group by a column", nil, "{}", "Coupon.gr2"],
  ["GR3 the group taken back in place", nil, "0", "Coupon.gr3"],
  ["GR4 the list of groups emptied", nil, "0", "Coupon.gr4"]
].freeze
