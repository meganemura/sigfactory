# An Array of attributes gives a list of records, and one that is asked at once
# for what no Array has raises there, so what comes back is one record.
# Active Support gives an Array names of its own.
# [name, nil, run-time value, target]
SHOP = {
  "insert" => [
    ["app/models/coupon.rb", "  # A class-level switch", <<~RUBY.gsub(/^(?=.)/, "  ")]
      def self.ha0(attrs) = create(attrs).tap(&:code)
      def self.ha1(attrs) = create!(attrs).tap { |made| made.orders.size }
      def self.ha2(attrs) = create(attrs).tap(&:to_param)
      def self.ha3(attrs) = create(attrs).tap { |made, | made&.code }
      def self.ha4(attrs) = create(attrs).tap { |made| made.code rescue nil }
      def self.ha5(attrs) = create(attrs).tap { |made| made.code if made.is_a?(Coupon) }
      def self.ha6(attrs) = create(attrs).tap { |made| made.presence }
      def self.ha7(attrs) = create(attrs).tap { |made| [1].select { |each| made.code } if attrs.nil? }

    RUBY
  ]
}.freeze
MADE = "Instance[%w[Coupon ApplicationRecord ActiveRecord::Base Object Kernel BasicObject]]"
CASES = [
  ["ha0 right, a name of the record", nil, MADE, "Coupon.ha0"],
  ["ha1 right, a name in a block", nil, MADE, "Coupon.ha1"],
  ["ha2 a name of Active Support", nil, "[]", "Coupon.ha2"],
  ["ha3 the first of a list", nil, "[]", "Coupon.ha3"],
  ["ha4 a rescue in the block", nil, "[]", "Coupon.ha4"],
  ["ha5 a test first", nil, "[]", "Coupon.ha5"],
  ["ha6 what every object answers", nil, "[]", "Coupon.ha6"],
  ["ha7 a test after", nil, "[]", "Coupon.ha7"]
].freeze
