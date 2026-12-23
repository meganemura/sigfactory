# Calls that may pass nil to a parameter whose body does not take nil. The
# interface lets nil through for them, so none of the right calls may be
# reported, and a value of a class without the methods still has to be, or the
# parameter has no interface. The methods of a case have a name of their own
# (NAME), as in overloads.rb.
bodies = {
  "One" => "def self.NAME(row) = \"\#{row.total}\"",
  "Two" => "def self.NAME(row)\n  row.total\n  row.note\nend",
  "Later" => "def self.NAME(row, quiet = false)\n  return 1 if quiet\n  row.total\nend",
  "Word" => "def self.NAME(row:) = row.total",
  "Block" => "def self.NAME(row)\n  [1].each { row.total }\n  row.note\nend",
}
values = {
  "First" => "Order.first", "FindBy" => "Order.find_by(id: Order.first!.id)", "Last" => "Order.order(:id).last", "Place" => "Order.all.to_a[0]", "Key" => "{ a: Order.first! }[:a]",
  "If" => "(Order.first! if Order.any?)", "Safe" => "Order.first&.itself", "Optional" => "Order.first!.customer.last_order", "Detect" => "Order.all.to_a.find { _1.total }",
}
bodies.each do |body, text|
  values.each do |value, call|
    own = "maybe_#{body}_#{value}".gsub(/(?<=[a-z])(?=[A-Z])/, "_").downcase
    given = body == "Word" ? "#{own}(row: #{call})" : "#{own}(#{call})"
    CASES["Maybe#{body}#{value}"] = [:maybe, "#{text.gsub("NAME", own)}\ndef self.go = #{given}\n"]
  end
end
# Both kinds of callers, ways to hold the nil, and what a flag makes of it.
{ "AndSure" => ["def self.NAME(row) = row.total", "NAME(Order.first!)\n  NAME(Order.first)"],
  "Variable" => ["def self.NAME(row) = row.total", "row = nil\n  row = Order.first! if Order.any?\n  NAME(row)"],
  "Guarded" => ["def self.NAME(row) = row.total", "row = Order.first\n  NAME(row) if row"],
  "GuardedByReturn" => ["def self.NAME(row) = row.total", "row = Order.first\n  return unless row\n  NAME(row)"],
  "Iterated" => ["def self.NAME(row) = row.total", "[Order.first, nil].each { |row| NAME(row) unless row.nil? }"],
  "InstanceVariable" => ["def self.NAME(row) = row.total", "@row = nil\n  @row ||= Order.first!\n  NAME(@row)"],
  "Memo" => ["def self.NAME(row) = row.total\ndef self.kept = @kept ||= Order.first", "NAME(kept)"],
  "Result" => ["def self.NAME(row) = row.total\ndef self.found(wanted)\n  return nil unless wanted\n  Order.first!\nend", "NAME(found(true))"],
  "Rescued" => ["def self.NAME(row) = row.total", "begin\n    NAME(Order.none.first)\n  rescue NoMethodError\n    1\n  end"],
  "Text" => ["def self.NAME(text) = text.upcase.strip", "NAME(Order.first!.note)\n  NAME(\"a\")"],
  "TextOrSymbol" => ["def self.NAME(text) = text.length", "NAME(Order.any? ? \"a\" : nil)\n  NAME(:a)\n  NAME([1])"],
  "Number" => ["def self.NAME(count) = count + 1", "NAME(Coupon.first!.percent)\n  NAME([1].first)"],
  "TwoPlaces" => ["def self.NAME(row, other)\n  row.total\n  other.name\nend", "NAME(Order.first, Customer.first)"],
  "OnePlaceOfTwo" => ["def self.NAME(row, other)\n  row.total\n  other.name\nend", "NAME(Order.first, Customer.first!)\n  NAME(Order.first!, Customer.first!)"],
  "Flag" => ["def self.NAME(row, full = false)\n  return row.to_s unless full\n  row.total\nend", "NAME(Order.first, true)\n  NAME(nil)\n  NAME(5)"],
  "FlagVariable" => ["def self.NAME(row, full = false)\n  return row.to_s unless full\n  row.total\nend", "full = Order.any?\n  NAME(Order.first, full)"],
  "Splat" => ["def self.NAME(*rows) = rows.first.total", "NAME(Order.first)"],
  "SplatArgument" => ["def self.NAME(row) = row.total", "NAME(*[Order.first])"],
  "HandedOn" => ["def self.NAME(row) = inner_NAME(row)\ndef self.inner_NAME(row) = row.total", "NAME(Order.first)"],
  "HandedOnBoth" => ["def self.NAME(row) = inner_NAME(row)\ndef self.inner_NAME(row) = row.total", "NAME(Order.first)\n  inner_NAME(Order.first!)"],
  "Initialize" => ["class Shown\n  def initialize(row) = @total = row.total\nend\ndef self.NAME(row) = Shown.new(row)", "NAME(Order.first)\n  Shown.new(Order.first)"],
  "SelfClass" => ["class Label\n  def self.of(row) = row.total\n  class Long < Label\n    def self.of(row) = super\n  end\nend", "Label.of(Order.first)\n  Label::Long.of(Order.first)"],
  "Override" => ["class Plain\n  def show_NAME(row) = row.total\nend\nclass Fancy < Plain\n  def show_NAME(row) = row.note.to_s + super.to_s\nend", "[Plain.new, Fancy.new].each { _1.show_NAME(Order.first) }"],
  "MethodObject" => ["def self.NAME(row) = row.total", "[Order.first].each(&method(:NAME))\n  NAME(Order.first)"],
  "Duck" => ["Row = Struct.new(:total)\ndef self.NAME(row) = row.total", "NAME(Row.new(1))\n  NAME(Order.first)\n  NAME([Row.new(1), nil].first)"],
  "DuckMissing" => ["class Any\n  def method_missing(name, *) = name\n  def respond_to_missing?(*) = true\nend\ndef self.NAME(row) = row.total", "NAME([Any.new, nil].first)"],
  "DuckDefined" => ["class Made\n  %w[to tal].join.then { |name| define_method(name) { 1 } }\nend\ndef self.NAME(row) = row.total", "NAME([Made.new, nil].first)"],
  "DuckSingleton" => ["def self.NAME(row) = row.total", "row = Customer.any? ? Customer.first! : nil\n  def row.total = 1\n  NAME(row)"],
  "DuckExtended" => ["module Totals\n  def total = 1\nend\ndef self.NAME(row) = row.total", "row = Customer.first\n  row.extend(Totals)\n  NAME(row)"],
  "Attribute" => ["def self.NAME(row) = row.total", "row = Customer.select(\"customers.*, 3 AS total\").first\n  NAME(row)"],
  "BlockParameter" => ["def self.NAME(rows) = rows.map { |row| row }.first", "NAME(Order.any? ? Order.all : nil)\n  NAME([1])"],
  "NilExtended" => ["def self.NAME(row) = row.to_a.size", "NAME(nil)\n  NAME([1])\n  NAME({ a: 1 })\n  NAME(Order.any? ? [1] : nil)"],
  "NilAnswersLater" => ["def self.NAME(row)\n  row.to_s\n  row.to_a\nend", "NAME(nil)\n  NAME([1])"],
  "KeywordDefault" => ["def self.NAME(row: nil)\n  row ||= Order.first!\n  row.total\nend", "NAME\n  NAME(row: nil)\n  NAME(row: Order.first)"],
}.each do |name, texts|
  own = "maybe_way_#{name.gsub(/(?<=[a-z])(?=[A-Z])/, "_").downcase}"
  methods, calls = texts.map { |text| text.gsub("NAME", own) }
  CASES["MaybeWay#{name}"] = [:maybe, "#{methods}\ndef self.go\n  #{calls}\nend\n"]
end
# A value of a class without the methods, with and without the nil, and nil alone.
{ "Class" => "NAME(Customer.first)", "ClassSure" => "NAME(Customer.first!)", "ClassAfter" => "NAME(Order.first)\n  NAME(Customer.first!)", "ClassAhead" => "NAME(Customer.first!)\n  NAME(Order.first)",
  "Nil" => "NAME(nil)", "NilAfter" => "NAME(Order.first)\n  NAME(nil)", "Number" => "NAME(Order.first)\n  NAME(3)", "Text" => "NAME(Order.first)\n  NAME(Order.first!.note)",
  "Both" => "NAME(Order.any? ? Customer.first! : Order.first)" }.each do |name, calls|
  own = "maybe_not_#{name.gsub(/(?<=[a-z])(?=[A-Z])/, "_").downcase}"
  CASES["MaybeNot#{name}"] = [:maybe_wrong, "def self.#{own}(row) = \"\#{row.placed_at}\"\ndef self.go\n  #{calls.gsub("NAME", own)}\nend\n"]
end
