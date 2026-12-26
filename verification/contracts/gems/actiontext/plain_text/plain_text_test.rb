# frozen_string_literal: true

# What the contract gives the gem, and what each type stands behind. It
# puts nothing on the pipeline's sheets.

require "minitest/autorun"
require_relative "../../../contract_case"
require_relative "plain_text"

class PlainTextTest < Minitest::Test
  include Contracts::ContractCase

  def test_both_give_a_string_behind_the_gate
    rows = Contracts::PlainText.gives
    assert_equal %w[ActionText::Content#to_plain_text ActionText::Fragment#to_plain_text], rows.map { _1.fetch(:method) }.sort
    assert(rows.all? { _1.fetch(:type) == "() -> ::String" && _1.fetch(:expands) == "library_plain_text" && _1.fetch(:closed) })
  end

  # The last step is what makes the value a String, so both stand on it.
  def test_both_stand_on_the_last_step
    assert(Contracts::PlainText.gives.all? { _1.fetch(:by).include?("ActionText::PlainTextConversion#remove_trailing_newlines") })
  end

  def test_it_writes_nothing_on_the_sheets
    text, report = written("plain_text", text: "class ::Parcel\nend\n", sources: {}, seen: Contracts::PlainText::SEEN)
    assert_equal "class ::Parcel\nend\n", text
    refute report.key?(:unresolved)
  end
end
