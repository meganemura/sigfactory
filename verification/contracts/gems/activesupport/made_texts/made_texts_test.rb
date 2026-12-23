# frozen_string_literal: true

# What the contract gives the gem, and what each type stands behind. It
# puts nothing on the pipeline's sheets.

require "minitest/autorun"
require_relative "../../../contract_case"
require_relative "made_texts"

class MadeTextsTest < Minitest::Test
  include Contracts::ContractCase

  def given = Contracts::MadeTexts.gives.to_h { [_1.fetch(:method), _1] }

  def test_the_types
    results = given.group_by { _2.fetch(:type).split(" -> ").last }.transform_values { |rows| rows.map(&:first).sort }
    assert_equal({
      "::String" => %w[ActiveSupport::Digest::<<self#hexdigest ActiveSupport::JSON::<<self#encode ActiveSupport::MessageVerifier#generate Array#to_sentence
                       String#demodulize String#parameterize String#remove String#singularize String#squish String#underscore],
      "::Hash[K, V]" => %w[Hash#compact_blank], "::Array[E]" => %w[Array#compact_blank], "untyped" => %w[String#truncate]
    }, results)
  end

  # An omission may be any object, so only the call without options has a
  # type. The overloads differ in their number of arguments, so a value the
  # checker does not know picks none.
  def test_truncate_has_a_type_without_options_alone
    assert_equal "(untyped) -> ::String | (untyped, untyped) -> untyped", given.fetch("String#truncate").fetch(:type)
  end

  # A lazy list includes Enumerable too, and gives no Array.
  def test_compact_blank_is_given_on_array_and_not_on_enumerable
    assert_equal "Enumerable", given.fetch("Array#compact_blank").fetch(:answered_by)
    refute given.key?("Enumerable#compact_blank")
  end

  def test_what_each_type_stands_behind
    assert(given.values.all? { _1.fetch(:closed) && _1.fetch(:library_value) })
    gates = given.transform_values { _1.fetch(:expands) }
    assert_equal ["Array#to_sentence", "ActiveSupport::MessageVerifier#generate"].sort, gates.select { _2.nil? }.keys.sort
    assert_equal "transliterated_strings", gates.fetch("String#parameterize")
    assert(given.select { |name, _| name.start_with?("String#") }.values.all? { _1.fetch(:core).include?("String#dup") })
  end

  def test_it_writes_nothing_on_the_sheets
    text, report = written("made_texts", text: "class ::Parcel\nend\n", sources: {}, seen: Contracts::MadeTexts::SEEN)
    assert_equal "class ::Parcel\nend\n", text
    refute report.key?(:unresolved)
  end
end
