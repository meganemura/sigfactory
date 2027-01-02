# frozen_string_literal: true

# Holds ShippedValue to its answers: each form of type against what it
# holds and what it does not, a wrong type that a contract gives, and the
# questions it refuses.

require "minitest/autorun"
require_relative "contract"
require_relative "shipped_value"

class ShippedValueTest < Minitest::Test
  def missed(type, *seen)
    contract = Class.new(Contracts::Contract)
    contract.gives("ParcelPost::Stamp#code", "() -> #{type}", by: ["ParcelPost::Stamp#code"])
    Contracts::ShippedValue.missed(contract, "ParcelPost::Stamp#code", seen)
  end

  def test_a_type_holds_what_was_seen_or_names_what_it_misses
    assert_empty missed("bool", "true", "false")
    assert_equal %w[true false], missed("::Symbol", "true", "false")
    assert_equal %w[nil], missed("::ParcelPost::Ink", "ParcelPost::Ink", "nil")
    assert_empty missed("::ParcelPost::Ink?", "ParcelPost::Ink", "nil")
    assert_empty missed("(::ParcelPost::Ink | false | nil)", "ParcelPost::Ink", "false", "nil")
    assert_equal %w[true], missed("(::ParcelPost::Ink | false | nil)", "true")
    assert_equal %w[Integer], missed("::String", "Integer", "String")
  end

  def test_an_array_is_held_by_its_elements
    assert_empty missed("::Array[::String]", ["String"], [])
    assert_equal [%w[String IPAddr]], missed("::Array[::String]", %w[String IPAddr])
    assert_equal [["String"]], missed("::String", ["String"])
    assert_empty missed("::Array[untyped]?", :array, "nil")
    # Nothing says that the elements are Strings.
    assert_equal [:array], missed("::Array[::String]", :array)
    assert_equal %w[Array], missed("::Array[::String]", "Array")
    assert_equal %w[Hash], missed("::Hash[::Symbol, ::Integer]", "Hash")
    assert_empty missed("::Hash[untyped, untyped]", "Hash")
  end

  def test_a_call_with_no_block_is_held_to_its_overload
    assert_empty missed("::String | [A] () { () -> A } -> A", "String")
    assert_equal %w[Integer], missed("::String | () { () -> untyped } -> untyped", "Integer")
    assert_empty missed("(::String | ::Symbol)", "Symbol")
    assert_raises(ArgumentError) { missed("::String | (untyped) -> ::Symbol", "String") }
    assert_raises(ArgumentError) { missed("::String | () ?{ () -> untyped } -> untyped", "String") }
  end

  def test_a_question_that_shows_nothing_is_refused
    assert_match(/name what the conformance saw/, assert_raises(ArgumentError) { missed("::String") }.message)
    assert_match(/no type that an observation can be held to/, assert_raises(ArgumentError) { missed("untyped", "String") }.message)
    contract = Class.new(Contracts::Contract) { def self.name = "ParcelStamps" }
    assert_match(/gives no ParcelPost::Stamp#ink/, assert_raises(ArgumentError) { Contracts::ShippedValue.missed(contract, "ParcelPost::Stamp#ink", ["nil"]) }.message)
  end
end
