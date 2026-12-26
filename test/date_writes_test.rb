# frozen_string_literal: true

require "test_helper"
require "sigfactory/doubts/date_writes"

class DateWritesTest < Minitest::Test
  def test_the_read_has_to_be_on_a_record_that_received_the_unknown_attributes
    column = "::Order#placed_at"
    call = Sigfactory::Parameters::Call.new(path: "a.rb", line: 3, name: "placed_at", kind: "typed", receiver: nil, receiver_type: nil, reached: [column], arguments: [], keywords: {}, spread: nil, gives: nil)
    scan = lambda do |setup, read = "note.placed_at", columns = Set[column]|
      Sigfactory::DateWrites.scan("def go(text)\n  #{setup}\n  #{read}\nend", [call], columns).defs.keys
    end
    ["note = Order.new; note.tap { |o| o.assign_attributes(text) }",
     "note = Order.new; note.tap { it.assign_attributes(text) }",
     "note = Order.new; note.tap { _1.attributes = text }",
     "note = Order.new; note.tap { |o| copy = o; copy.attributes = text }",
     "other = Order.new(text); note, = [other]", "_, note = nil, Order.new(text)",
     "note = Order.new; (o, _), = [[note, nil]]; o.attributes = text"].each do |setup|
      assert_equal [1], scan.call(setup), setup
    end
    assert_equal [1], scan.call("nil", "Order.new.tap { |v| v.assign_attributes(text) }.placed_at")
    assert_empty scan.call("Order.new.tap { |v| v.assign_attributes(text) }", "Order.new.tap { |v| v.id }.placed_at")
    assert_empty scan.call("note, _ = [Order.new, Order.new(text)]")
    ["note = Order.new(JSON.parse(text))", "note = Order.new(**text)", "note = Order.new; note.assign_attributes(text)",
     "other = Order.new(text); note = other", "note = Order.new; other = note; other.attributes = text",
     "note = Order.new; [1].each { note.assign_attributes(text) }"].each do |setup|
      assert_equal [1], scan.call(setup), setup
      assert_empty scan.call(setup, "note.placed_at", Set["::Other#placed_at"])
    end
    ["Order.new(text)", "(Order.new(text))", "((Order.new(text)))", "(other = Order.new(text))", "(@order = Order.new(text))",
     "(row = text; Order.new(row))", "Order.new(text).itself", "Order.new(text).tap { |one| one.id }"].each do |receiver|
      assert_equal [1], scan.call("nil", "#{receiver}.placed_at"), receiver
      assert_empty scan.call("nil", "#{receiver.sub(/new\([^)]*\)/, 'new')}.placed_at"), receiver
    end
    ["note = Order.new", "note = Order.new(name: text)", "note = Order.new; other = Order.new; other.assign_attributes(text)",
     "note = Order.new; Order.new.assign_attributes(text)", "note = Order.new; note.assign_attributes({})"].each do |setup|
      assert_empty scan.call(setup), setup
    end
  end
end
