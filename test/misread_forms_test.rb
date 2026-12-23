# frozen_string_literal: true

require "test_helper"

# The forms that the checkers read in another way than Ruby: which defs hold
# one, and which lines carry a value in them.
class MisreadFormsTest < Minitest::Test
  def scan(text) = Sigfactory::MisreadForms.scan(text)

  def test_a_block_that_spreads_an_array_in_another_way
    text = "def get(rows)\n  @last = rows.map { |key, value = 2| value }\n  keep(1)\nend\n"
    found = scan(text)
    assert_equal({ 1 => "it holds a block with a default beside another parameter on line 2, which the checker reads in another way than Ruby" }, found.defs)
    assert_equal Set[2, 3], found.lines
    [
      "a { |b = 1, c| c }", "a { |b = 1, c = 2| c }", "a { |b, c = 1, *d| c }", "a { |b = 1, *c| c }", "a { |b,\n  c = 1| c }", "a { |b, c: 1| b }", "a { |b, c:| b }", "a { |b, **c| b }", "a { |b = 1, c: 1| b }",
      "super { |b, c = 1| c }", "super() { |b, c: 1| b }", "a(&->(b) { b })", "a(&(->(b) { b }))", "a(&lambda { |b| b })", "a & 1; b(& ->(c) { c })"
    ].each { |line| assert_equal [2], scan("\ndef get(x) = (#{line})").defs.keys, line }
  end

  def test_the_other_blocks_read_the_same
    [
      "a { |b| b }", "a { |b = 1| b }", "a { |b, c| c }", "a { |b, *c| c }", "a { |b, (c, d)| c }", "a { |b, c, d: 1| c }", "a { |*b, c: 1| b }", "a { |b; c| b }", "a { |b, &c| b }", "a { |c: 1| c }", "a { b = 1 || 2 }",
      "lambda { |b, c = 1| c }", "define_method(:x) { |b, c = 1| c }", "->(b, c = 1) { c }", "a(&-> { 1 })", "a(&b)", "a(&:b)", "a(b, ->(c) { c })"
    ].each { |line| assert_empty scan("def get(x) = (#{line})").defs, line }
    assert_empty scan("def get = a { |b, c = ").defs
  end

  # A `Hash[pairs]` in no def gives the lines alone.
  def test_a_hash_made_of_pairs_by_the_call_the_checker_found
    call = Sigfactory::Parameters::Call.new(path: "a.rb", line: 2, name: "[]", kind: "typed", receiver: "Hash", receiver_type: "singleton(::Hash)", reached: ["::Hash.[]"], arguments: [], keywords: {}, spread: nil)
    hashes = ->(line, row = call) { Sigfactory::MisreadForms.hashes("def get(rows)\n  @a = #{line}\nend", [row]) }
    assert_equal({ 1 => "it calls `Hash[]` with one value on line 2, which the checker reads in another way than Ruby" }, hashes.call("Hash[rows]").defs)
    assert_equal Set[2], hashes.call("Hash[rows]").lines
    ["kind[rows]", "Hash.[](rows)", "Hash[*rows]"].each { assert_equal [1], hashes.call(_1).defs.keys, _1 }
    ["Hash[1, 2]", "Hash[a: 1]", "Hash[{ a: 1 }]", "Hash[]", "rows.to_h"].each { assert_empty hashes.call(_1).defs, _1 }
    assert_empty hashes.call("rows[1]", call.with(reached: ["::Array#[]"])).defs
    assert_equal [{}, Set[2]], Sigfactory::MisreadForms.hashes("\n@a = Hash[rows]", [call]).then { [_1.defs, _1.lines] }
  end
end
