# frozen_string_literal: true

# A local that `||=` or `&&=` writes again with a record keeps the record's
# class. A list, a query, a value of another class, or a write the checker
# reads another way must not get lost behind it. Each value is what a run of
# the method gives when the tables hold a row each.
order = "Instance[%w[Order]]"
customer = "Instance[%w[Customer]]"
BODIES = {
  "right: found, then another way" => ["order = Order.find_by(note: note)\norder ||= Order.first if note\norder", order],
  "right: found, then written to" => ["order = Order.find_by(note: note)\norder ||= Order.find(1)\norder.note = \"b\" if note\norder", order],
  "right: alone" => ["order ||= Order.first\norder", order],
  "a new one" => ["order = Order.find_by(note: note)\norder ||= Order.new\norder", "Instance[%w[Order]]"],
  "another class" => ["one = Order.find_by(note: note)\none ||= Customer.first\none", customer],
  "another class behind a test" => ["one = Order.first if note == 1\none ||= Customer.first\none", customer],
  "a string" => ["one = Order.find_by(note: note)\none ||= \"none\"\none", "\"none\""],
  "and, its text" => ["one = Order.first\none &&= one.note\none", "\"b\""],
  "and, the old one" => ["one = Order.find_by(note: note)\none &&= one.note\none", "\"x\""],
  "nil given back" => ["one = nil\none ||= Order.find_by(note: note)\none", "nil"],
  "false first" => ["one = false\none &&= Order.first\none", "false"],
  "false, then a record" => ["one = false\none ||= Order.first\none", order],
  "a list of records" => ["rows ||= [Order.first]\nrows << note\nrows.last", "\"x\""],
  "a list by another name" => ["rows ||= [Order.first]\nmore ||= rows\nmore << note\nrows.last", "\"x\""],
  "a record of a list" => ["rows = [Order.first]\none ||= rows\none << note\nrows.last", "\"x\""],
  "a query made a list" => ["rows ||= Order.all.to_a\nrows << note\nrows.last", "\"x\""],
  "a query" => ["rows = Order.find_by(note: note)\nrows ||= Order.all\nrows", "Instance[%w[Order::ActiveRecord_Relation ActiveRecord::Relation]]"],
  "in a block" => ["one = Order.find_by(note: note)\n[1].each { one ||= Customer.first }\none", customer],
  "in a block, then again" => ["one ||= Order.first\n[1].each { one = note }\none", "\"x\""],
  "in a rescue" => ["begin\n  one ||= Order.first\n  raise \"a\"\nrescue\n  one &&= note\nend\none", "\"x\""],
  "in a loop" => ["one = nil\n2.times do |at|\n  one = note if at == 1\n  one ||= Order.first\nend\none", "\"x\""],
  "in a while" => ["one = nil\nat = 0\nwhile at < 2\n  one ||= Order.first if at == 0\n  one &&= Customer.first if at == 1\n  at += 1\nend\none", customer],
  "a list on the record" => ["order ||= Order.first\nrows = (@rows ||= [1])\nrows << note\n@rows.last", "\"x\""],
  "a parameter" => ["note ||= Order.first\nnote", "\"x\""],
  "a list the record holds" => ["order = Order.find_by(note: note)\norder ||= Order.first\nrows = order.line_items.to_a\nrows << note\nrows.last", "\"x\""],
  "a class below" => ["one = Coupon.find_by(code: note)\none ||= GiftCoupon.first\none", "Instance[%w[GiftCoupon Coupon]]"]
}.freeze
SHOP = {
  "config" => "\nSigfactory.infer_types = true\n",
  "write" => {
    "app/models/record_keeper.rb" => "class RecordKeeper\n#{BODIES.values.map.with_index { |(body, *), at| "  def kept#{at}(note)\n#{body.gsub(/^/, "    ")}\n  end\n" }.join("\n")}end\n"
  }
}.freeze
CASES = BODIES.map.with_index { |(name, (_, value)), at| [name, nil, value, "RecordKeeper#kept#{at}"] }.freeze
