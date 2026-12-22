# frozen_string_literal: true

# Model attributes whose reader gives a value outside the type that main
# writes, with inference off as well. Each class is a model of its own on
# the table orders. RUN=1 in the shop prints what Rails gives.
FORMS = {
  # BigDecimal#round(0) is an Integer, and the type calls it for its scale.
  "Scale" => ["  attribute :fee, :decimal, scale: 0\n", "fee", 'new(fee: "12.5").fee', "13"],
  # The control. It reads 12.5, a BigDecimal, which the probe cannot load.
  "ScaleTwo" => ["  attribute :fee, :decimal, scale: 2\n", "fee", 'new(fee: "12.5").fee', "nil"],
  # The alias writes its own reader over the column's.
  "Aliased" => ["  alias_attribute :note, :customer_id\n", "note", "new(customer_id: 7).note", "7"],
  # Every generated reader calls it on self.
  "Read" => ["  def _read_attribute(name, &)\n    super || \"none\"\n  end\n", "coupon_id", "new.coupon_id", '"none"']
}.freeze
PICK = ENV["ONLY"] ? FORMS.slice(*ENV["ONLY"].split(",")) : FORMS
SHOP = {
  "write" => PICK.to_h { |name, (body, reader, *)|
    ["app/models/#{name.gsub(/(?<!^)([A-Z])/, '_\1').downcase}_fee.rb", "class #{name}Fee < ApplicationRecord\n  self.table_name = \"orders\"\n\n#{body}\n  def shown = #{reader}\nend\n"]
  }
}.freeze
CASES = PICK.map { |name, (_, _, _, value)| [name, nil, value, "#{name}Fee#shown"] }.freeze
if ENV["RUN"]
  PICK.each { |name, (_, _, code, _)| puts "#{name} #{Object.const_get("#{name}Fee").instance_eval(code).inspect}" }
end
