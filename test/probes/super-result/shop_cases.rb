# A model's def that replaces a method Rails generates for a column or an
# association reaches it with super. With SIGFACTORY_SUPER_RESULT the def
# takes the column's or the association's type, only where the booted
# class says super reaches Rails' own method: a module the class includes
# later that defines the name comes first, and its value is what super
# gives.
# [name, nil, run-time value, target]
SHOP = {
  "write" => {
    "app/models/quantity_fix.rb" => <<~RUBY
      module QuantityFix
        def quantity = "many"
      end
    RUBY
  },
  "insert" => [
    ["app/models/line_item.rb", "  belongs_to :order", <<~RUBY]
      include QuantityFix

      def sku = super
      def order = super
      def quantity = super
      def sku=(value)
        super(value.to_s.strip)
      end
      def unit_price = super&.to_s

    RUBY
  ]
}.freeze
CASES = [
  ["SR1 a column reader's super", nil, '"A-1"', "LineItem#sku"],
  ["SR2 an association reader's super", nil, "Instance[%w[Order ApplicationRecord ActiveRecord::Base Object BasicObject]]", "LineItem#order"],
  ["SR3 a module included later answers super first", nil, '"many"', "LineItem#quantity"],
  ["SR4 a column writer's super", nil, '"A-1"', "LineItem#sku="],
  ["SR5 a call on the column reader's super", nil, '"250"', "LineItem#unit_price"],
  ["SR6 a record from new reads nil", nil, "nil", "LineItem#sku"],
  ["SR7 a record from new reads no order", nil, "nil", "LineItem#order"]
].freeze
