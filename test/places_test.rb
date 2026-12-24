# frozen_string_literal: true

require "test_helper"
require "sigfactory/doubts/collection_flow"

class PlacesTest < Minitest::Test
  FLOW = Sigfactory::CollectionFlow

  # Each text reads `a` once. The first ones leave it where it is.
  def test_a_read_keeps_the_places_only_where_the_value_goes_no_further
    ["a.first", "a&.first", "a", "return a", "x, y = a", "x, *y = a; 1", "1 if a", "a ? 1 : 2", "1 while a", "a && 1", "!a", "\"\#{a}\"", "a; 1", "b = a", "@b = a; 1",
     "(a || c).first", "(c ? a : 1)", "begin; a; rescue; 1; end", "begin; 1; rescue; 2; rescue TypeError; a; end", "a.each { 1 }", "a.to_a.first", "for x in a do 1 end", "case c\nwhen 1 then a\nend",
     "[1].each { a.first }"].each { |text| assert read(text) { |places, node| places.kept?(node) }, text }
    ["a.shift", "a.to_a.shift", "a.to_a", "b = a.to_a; 1", "f(a)", "c == a", "f(&a)", "[a]", "[*a]", "{ k: a }", "f { a }", "-> { a }", "f { break a }", "f { next a }", "f { return a }", "return a, 1", "yield a",
     "a => b", "a in [b]", "case a\nwhen C then 1\nend", "case a\nin C then 1\nend", "case 1\nwhen a then 1\nend", "f { x, y = a }", "f { b = a }", "f { a.each { 1 } }", "a[0] ||= 1", "a.b = 1", "super(a)",
     "f { c ? a : 1 }", "f { begin; 1; rescue; a; end }"].each { |text| refute read(text) { |places, node| places.kept?(node) }, text }
  end

  def test_a_value_leaves_by_a_block_or_an_early_exit_or_a_case
    ["f { a }", "-> { a }", "f { break a }", "f { next a, 1 }", "f { a.to_a }", "f { a << 1 }", "f { a.sort! }", "c.each { break a }", "f { c || a }", "case a\nwhen C then 1\nend", "case a\nin ^(b) then 1\nend"].each do |text|
      assert read(text) { |places, node| places.leaves?(node, false) }, text
    end
    ["f { a.first }", "c.each { a << 1 }", "f { a; 1 }", "f { 1 if a }", "f { a && 1 }", "a", "f(a)", "case a\nin C then 1\nend"].each { |text| refute read(text) { |places, node| places.leaves?(node, false) }, text }
    assert(read("f { a.first }") { |places, node| places.leaves?(node, true) })
    refute(read("f { a.size }") { |places, node| places.leaves?(node, true) })
  end

  private

  def read(text)
    fn = Prism.parse("def m(a, b, c)\n#{text}\nend").value.statements.body.first
    node = fn.body.breadth_first_search { _1.is_a?(Prism::LocalVariableReadNode) && _1.name == :a }
    yield Sigfactory::Places.new(fn, FLOW::PLACE_READS, FLOW::PLACE_BACK, FLOW::GIVES_BACK, ->(call) { call.name == :each }), node
  end
end
