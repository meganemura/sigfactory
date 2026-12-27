# frozen_string_literal: true

# What the contract gives the gem, and what each type stands behind. It
# puts nothing on the pipeline's sheets.

require "minitest/autorun"
require_relative "../../../contract_case"
require_relative "made_texts"

class MadeTextsTest < Minitest::Test
  include Contracts::ContractCase

  def given = Contracts::MadeTexts.gives.to_h { [_1.fetch(:method), _1] }

  def test_humanize_keeps_both_keywords_and_the_optional_block
    assert_equal "(?capitalize: untyped, ?keep_id_suffix: untyped) ?{ (untyped) -> untyped } -> ::String", given.fetch("String#humanize").fetch(:type)
  end

  def test_pluralize_preserves_the_optional_block_and_both_parameters
    assert_equal "(?untyped count, ?untyped locale) ?{ (untyped) -> untyped } -> ::String", given.fetch("String#pluralize").fetch(:type)
  end

  def test_remove_bang_keeps_the_receiver_and_accepts_the_same_calls
    assert_equal "(*untyped patterns) ?{ (untyped) -> untyped } -> self", given.fetch("String#remove!").fetch(:type)
  end

  def test_the_types
    results = given.group_by { _2.fetch(:type).split(" -> ").last }.transform_values { |rows| rows.map(&:first).sort }
    assert_equal({
      "::String" => %w[ActiveSupport::Digest::<<self#hexdigest ActiveSupport::JSON::<<self#encode ActiveSupport::MessageVerifier#generate Array#to_sentence
                       String#demodulize String#humanize String#parameterize String#pluralize String#remove String#singularize String#squish String#truncate String#underscore],
      "self" => %w[String#remove!],
      "::Hash[K, untyped]" => %w[Hash#compact_blank], "::Array[untyped]" => %w[Array#compact_blank]
    }, results)
  end

  # An omission may be any object, so only the call without options has a
  # type. The overloads differ in their number of arguments, so a value the
  # checker does not know picks none. The one with options stands first: a
  # checker takes a hash splat for no argument where nothing takes it.
  def test_truncate_has_a_type_without_options_alone
    assert_equal "(untyped, untyped) -> untyped | (untyped) -> ::String", given.fetch("String#truncate").fetch(:type)
  end

  # A lazy list includes Enumerable too, and gives no Array.
  def test_compact_blank_is_given_on_array_and_not_on_enumerable
    assert_equal "Enumerable", given.fetch("Array#compact_blank").fetch(:answered_by)
    refute given.key?("Enumerable#compact_blank")
  end

  def test_what_each_type_stands_behind
    assert(given.values.all? { _1.fetch(:closed) && _1.fetch(:library_value) })
    gates = given.transform_values { _1.fetch(:expands) }
    assert_equal ["Array#to_sentence"], gates.select { _2.nil? }.keys.sort
    assert_equal "transliterated_strings", gates.fetch("String#parameterize")
    assert(given.select { |name, _| name.start_with?("String#") }.values.all? { _1.fetch(:core).include?("String#dup") })
  end

  # The Inflector extends itself, and I18n a module of its own, so a def on
  # the module answers ahead of the def that the contract read.
  def test_each_call_on_a_module_asks_the_module
    %w[demodulize humanize underscore pluralize singularize parameterize].each do |name|
      row = given.fetch("String##{name}")
      row.fetch(:by).grep(/\A(?:ActiveSupport::Inflector|I18n::Base)#/).each do |body|
        asked = body.sub("I18n::Base#", "I18n::<<self#").sub("Inflector#", "Inflector::<<self#")
        assert_includes row.fetch(:core), asked
      end
    end
  end

  def test_it_writes_nothing_on_the_sheets
    text, report = written("made_texts", text: "class ::Parcel\nend\n", sources: {}, seen: Contracts::MadeTexts::SEEN)
    assert_equal "class ::Parcel\nend\n", text
    refute report.key?(:unresolved)
  end
end
