# frozen_string_literal: true

require "test_helper"
require "sigfactory/block_types"

# What a method hands its block, and which defs show all of it.
class BlockTypesTest < Minitest::Test
  B = Sigfactory::BlockTypes

  def found(body, parameters = "") = B.read("class Cart\n  def each#{parameters}\n#{body}\n  end\nend\n").first

  def test_a_def_that_only_yields_plain_values
    { "yield 1" => [1], "yield self, 1" => [2], "yield 1\nyield 2" => [1, 1], "list.map { yield _1 }" => [1], "return enum_for(:each) unless block_given?\nyield 1" => [1], "-> { yield 1 }.call" => [1] }
      .each { |body, sizes| assert_equal [sizes], found(body).map { |each| each.yields.map(&:size) }, body }
    assert_equal 1, found("yield 1", "(&block)").size, "a block with a name that nothing reads"
  end

  def test_a_block_that_other_code_may_get
    [
      "yield", "yield(*list)", "yield 1, 2\nyield 1", "yield(a: 1)", "yield 1, **row", "yield 1\nsuper", "yield 1\nsuper()", "yield 1\nbinding", "yield 1\nProc.new", "yield 1\nproc", "yield 1\nsend(:each)",
      "yield 1\ninstance_eval(text)", "yield <<~A\n  a\nA", "1"
    ].each { assert_empty found(_1), _1 }
    assert_empty found("yield 1\nkeep(&block)", "(&block)")
    assert_empty found("yield 1\nblock.call(2)", "(&block)")
    assert_empty found("yield 1\nkeep(&)", "(&)")
    assert_empty found("yield 1\nkeep(...)", "(...)")
    assert_empty B.read("def each = (yield 1").first, "a text that does not parse"
  end

  # The checker reads the text with each value in a local of its own.
  def test_the_text_with_the_values_in_locals
    [["def go\n  yield size, \"é\"\n  yield(list[0], 2)\nend\n", [[3, "é"], [7, 2]]], ["def go = yield((yield 1, 2), 3)\n", [[1, 2], [nil, 3]]]].each do |text, given|
      read, written = B.read(text)
      assert_equal text.lines.size, written.lines.size
      assert_equal [2, 2], read.first.yields.map(&:size)
      read.first.yields.flatten.each { assert_includes written, "(#{_1} = (" }
      object = Struct.new(:size, :list).new(3, [7])
      object.instance_eval(written)
      assert_equal given, [].tap { |all| object.go { |a, b| all << [a, b]; nil } }
    end
  end

  def types(yields, whole: true)
    names = yields.each_with_index.map { |places, index| places.each_index.map { "#{index}_#{_1}" } }
    given = yields.each_with_index.flat_map { |places, index| places.each_with_index.map { |types, place| ["#{index}_#{place}", [types].flatten] } }.to_h
    B.types(B::Found.new(lines: 1..2, name: "each", yields: names), given) { whole }
  end

  def test_the_type_of_each_place
    assert_equal ["::Integer"], types([["::Integer"]])
    assert_equal ["::Integer | ::String", "self"], types([["::Integer", "self"], ["::String", "self"]])
    assert_equal ["::Order | nil"], types([["(::Order | nil)"]])
    assert_equal ["::Order | nil"], types([["::Order?"]])
    assert_equal %w[untyped ::Integer], types([["untyped", "::Integer"]])
    assert_equal %w[untyped ::Integer], types([["::String", "::Integer"], ["untyped", "::Integer"]])
    assert_equal %w[untyped ::Integer], types([[[], "::Integer"]]), "a value that the checker never read"
    assert_equal %w[untyped ::Integer], types([["{ id: ::Integer }", "::Integer"]])
    assert_equal %w[untyped ::Integer], types([["^(::Integer) -> ::String", "::Integer"]])
    assert_equal %w[untyped ::Integer], types([["top", "::Integer"]])
    assert_nil types([["untyped"]])
  end

  # The block may put anything into a list it is handed.
  def test_a_list_says_nothing_of_its_elements
    assert_equal ["::Array[untyped]", "::Hash[untyped, untyped]"], types([["::Array[::Integer]", "::Hash[::Symbol, ::Array[[::Integer, ::String]]]"]])
  end

  # Ruby takes a lone value apart for a block with two parameters.
  def test_a_lone_value_that_may_be_a_list_has_no_type
    assert_nil types([["::Pair"]], whole: false)
    assert_equal ["::Pair", "::Integer"], types([["::Pair", "::Integer"]], whole: false)
    %w[nil bool ::String ::Hash[::Symbol,\ ::Integer]].each { assert B.whole?(_1), _1 }
    %w[self ::Array[::Integer] ::Order singleton(::Order)].each { refute B.whole?(_1), _1 }
  end
end
