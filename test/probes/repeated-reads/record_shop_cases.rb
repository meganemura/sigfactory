# frozen_string_literal: true

# A column that can be nil is tested, and the record changes before the next
# read, by a way that the checker does not follow. Each class answers nil at
# run time but Copied, the control, which keeps the value that it tested.
BODIES = {
  "Named" => ["other = order", "return \"x\" unless order.note", "other.note = nil", "order.note"],
  "Handed" => ["return \"x\" unless order.note", "clear(order)", "order.note"],
  "Keyed" => ["order.customer_id = 1", "return 0 unless order.customer_id", "other = order", "other.customer = nil", "order.customer_id"],
  "Copied" => ["note = order.note", "return \"x\" unless note", "clear(order)", "note"]
}.freeze
SHOP = { "write" => BODIES.to_h do |name, body|
  ["app/models/#{name.downcase}.rb", "class #{name}\n  def go\n    order = Order.new(note: \"t\")\n    #{body.join("\n    ")}\n  end\n  def clear(order) = order.note = nil\nend\n"]
end }.freeze
CASES = BODIES.keys.map { |name| [name, nil, name == "Copied" ? "\"t\"" : "nil", "#{name}#go"] }.freeze
