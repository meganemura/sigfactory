# Models whose readers give another value than the column's or the declared
# type says. Each class is a model of its own on the table orders, and the
# value is what Rails 8.1 gives at run time.
# [name, nil, run-time value, target]
FORMS = {
  # BigDecimal#round(0) is an Integer, and the type rounds to its scale.
  "Scale" => ["attribute :fee, :decimal, scale: 0", "fee", "13"],
  "Tens" => ["attribute :fee, :decimal, scale: -1", "fee", "10"],
  "Cents" => ["attribute :fee, :decimal, scale: 2", "fee", "Instance[%w[BigDecimal Numeric Comparable Object Kernel BasicObject]]"],
  # No scale, so no rounding; and a scale whose rounding is not known.
  "Unscaled" => ["attribute :fee, :decimal, scale: false", "fee", "Instance[%w[BigDecimal Numeric Comparable Object Kernel BasicObject]]"],
  "Floating" => ["attribute :fee, :decimal, scale: 1.0", "fee", "Instance[%w[BigDecimal Numeric Comparable Object Kernel BasicObject]]"],
  # The alias writes its own reader over the column's.
  "Aliased" => ["alias_attribute :note, :customer_id", "note", "7"],
  # The attribute total gives total_was too, and it comes first.
  "Was" => ["attribute :total_was, :string, default: \"a\"", "total_was", "0"],
  # Every reader that Rails makes calls it on self.
  "Read" => ["def _read_attribute(name, &) = super || \"none\"", "coupon_id", '"none"'],
  "Plain" => ["def self.label = \"a\"", "coupon_id", "3"]
}.freeze
SHOP = {
  "write" => FORMS.to_h { |name, (body, reader, _)|
    ["app/models/#{name.downcase}_fee.rb", "class #{name}Fee < ApplicationRecord\n  self.table_name = \"orders\"\n\n  #{body}\n\n  def shown = #{reader}\nend\n"]
  }.merge(
    "app/models/below_fee.rb" => "class BelowFee < ApplicationRecord\n  self.table_name = \"orders\"\n\n  def shown = coupon_id\nend\n",
    "app/models/special_fee.rb" => "class SpecialFee < BelowFee\n  def _read_attribute(name, &) = super || \"none\"\nend\n"
  )
}.freeze
CASES = [*FORMS.map { |name, (_, _, value)| ["#{name}: a declared reader", nil, value, "#{name}Fee#shown"] },
         ["a model below answers the read", nil, '"none"', "BelowFee#shown"]].freeze
