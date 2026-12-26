# frozen_string_literal: true

require "test_helper"

# The blocks that take apart a value which the checkers do not: which types
# of a receiver they follow, by the name of the call.
class SpreadBlocksTest < Minitest::Test
  def held?(block, type, name = "map", mixed: [])
    call = Sigfactory::Parameters::Call.new(path: "a.rb", line: 2, name:, kind: "method", receiver: nil, receiver_type: type, reached: [], arguments: [], keywords: {}, spread: nil)
    Sigfactory::SpreadBlocks.scan("def get(rows)\n  rows.#{name} #{block}\nend\n", [call], mixed.to_set).defs.any?
  end

  LIST = "::Array[::Integer]"

  def test_one_value_over_several_parameters
    [LIST, "[::Integer, #{LIST}?]", "::Integer?", "::Integer | ::String", "untyped", "nil", ":a | 1"].each { |type| refute held?("{ |a, b| b }", "::Array[#{type}]"), type }
    ["#{LIST}?", "#{LIST} | ::String", "[::Integer] | [::String]", "::Order", "::Order | nil", "self"].each { |type| assert held?("{ |a, b| b }", "::Array[#{type}]"), type }
    ["{ |a| a }", "{ _1 }", "{ it }", "{ |a; b| a }", "{ |a, &b| a }", "{ 1 }", "(&:to_s)"].each { |block| refute held?(block, "::Array[#{LIST}?]"), block }
    ["{ |a, *b| b }", "{ |a,| a }", "{ _2 }", "{ |(a, b)| b }", "do |a, b| b end"].each { |block| assert held?(block, "::Array[#{LIST}?]"), block }
  end

  def test_a_value_in_a_value
    refute held?("{ |a, (b, c)| c }", "::Hash[::Symbol, #{LIST}]")
    refute held?("{ |k, v| v }", "::Hash[::Symbol, #{LIST}?]")
    assert held?("{ |a, (b, c)| c }", "::Hash[::Symbol, #{LIST}?]")
    refute held?("{ |(a, b), i| b }", "::Enumerator[[#{LIST}, ::Integer], void]")
    assert held?("{ |(a, b), i| b }", "::Enumerator[[#{LIST}?, ::Integer], void]")
    refute held?("{ |a, i| i }", "::Enumerator[[#{LIST}?, ::Integer], void]")
  end

  def test_what_each_name_hands_the_block
    one = "::Array[#{LIST}?]"
    refute held?("{ |a, i| a }", one, "each_with_index")
    assert held?("{ |(a, b), i| b }", one, "each_with_index")
    refute held?("{ |sum, a| a }", one, "inject")
    assert held?("{ |sum, (a, b)| a }", one, "inject")
    refute held?("{ |a, b| a }", one, "sort")
    assert held?("{ |a, (b, c)| a }", one, "sort")
    refute held?("{ |a, b| a }", one, "each_slice")
    assert held?("{ |a, (b, c)| c }", one, "each_slice")
    refute held?("{ |(a, b)| b }", LIST, "then")
    assert held?("{ |(a, b)| b }", "#{LIST}?", "then")
    refute held?("{ |a, b| b }", "::Shop", "each_part")
    assert held?("{ |a, b| b }", one, "each_part")
    assert held?("{ |a, b| b }", "::Shop", "each_part", mixed: [:each_part])
  end

  def test_a_for_that_takes_apart
    scan = ->(line) { Sigfactory::SpreadBlocks.scan("def get(rows)\n  #{line}\nend\n", [], Set.new).defs.any? }
    assert scan.("for a, b in rows do @x = b end")
    refute scan.("for a in rows do @x = a end")
  end

  def test_the_signatures_that_hand_a_block_an_array_or_another_value
    text = "class String\n  def scan: (Regexp) { (String | Array[String?]) -> void } -> self\n  def part: () { ([Integer]?) -> void } -> void\n  def two: () { (Integer, [String]) -> void } -> void\n  def list: () { (Array[Integer | nil]) -> void } -> void\nend\n"
    assert_equal Set[:scan, :part], Sigfactory::Declarations.mixed_blocks([text])
  end
end
