# frozen_string_literal: true

require_relative "test_helper"

class LiteralArgumentsTest < Minitest::Test
  def test_a_literal_keeps_its_type_by_its_place
    found = Sigfactory::LiteralArguments.of("box.put(1, x, :a, \"b\#{x}\", 1.5, nil, idle: true, y: y, z: 'c')\n")
    assert_equal [{ 0 => "::Integer", 2 => "::Symbol", 3 => "::String", 4 => "::Float", 5 => "nil" }, { "idle" => "bool", "z" => "::String" }], found.fetch([1, "put"])
  end

  # The elements may be in doubt, and the class of a list or a hash is not.
  def test_a_list_and_a_hash_keep_their_class
    assert_equal [{ 0 => "::Array[untyped]", 1 => "::Hash[untyped, untyped]" }, { "at" => "::Array[untyped]" }], Sigfactory::LiteralArguments.of("put([x], { a: x, **y }, at: [])\n").fetch([1, "put"])
  end

  # The places after a splat are not told, and neither is a key beside a hash
  # that may hold it too.
  def test_what_a_splat_may_move_is_no_literal
    assert_equal [{ 0 => "::Integer" }, {}], Sigfactory::LiteralArguments.of("put(1, *rest, 2, a: 1, **more)\n").fetch([1, "put"])
  end

  # Two calls of one name on a line keep what both pass.
  def test_two_calls_on_one_line_keep_what_both_spell
    assert_equal [{ 0 => "::Integer" }, { "a" => "::Symbol" }], Sigfactory::LiteralArguments.of("put(1, 2, a: :b, c: 1); put(3, x, a: :d)\n").fetch([1, "put"])
  end

  def test_the_last_value_under_a_key_wins
    assert_equal [{}, {}], Sigfactory::LiteralArguments.of("put(a: 1, a: n)\n").fetch([1, "put"])
    assert_equal [{}, { "a" => "::Symbol" }], Sigfactory::LiteralArguments.of("put(a: n, a: :b)\n").fetch([1, "put"])
  end

  def test_a_computed_key_may_be_any_of_the_others
    computed = ->(text) { Sigfactory::LiteralArguments.with_computed_keys(text).to_a }
    assert_equal [[1, "put"]], computed.("put(a: 1, k => :b)")
    assert_equal [[1, "put"]], computed.(%(put(a: 1, "la\#{x}": :b)))
    assert_empty computed.(%(put(a: 1, "b" => :b, "c-d": 1, :e => 2) if x => Integer))
    assert_equal [{}, {}], Sigfactory::LiteralArguments.of("put(a: 1, k => :b)\n").fetch([1, "put"])
  end

  def test_the_rest_of_the_call_is_untyped
    call = Sigfactory::Parameters::Call.new(path: "a.rb", line: 1, name: "put", kind: "typed", receiver: nil, receiver_type: nil, reached: [], arguments: [["int", "::Integer"], ["lvar", "::String"], ["self", "::Crate"]], keywords: { "a" => "::Symbol", "b" => "::String" }, spread: nil)
    kept = Sigfactory::LiteralArguments.kept(call, [{ 0 => "::Integer" }, { "a" => "::Symbol" }])
    assert_equal [[["int", "::Integer"], ["lvar", "untyped"], ["self", "::Crate"]], { "a" => "::Symbol", "b" => "untyped" }], [kept.arguments, kept.keywords]
  end
end
