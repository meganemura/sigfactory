# frozen_string_literal: true

# What the contract gives the gem: a bool, or nil for valid? alone. It puts
# nothing on the pipeline's sheets, and stops where the conformance saw
# another answer.

require "minitest/autorun"
require_relative "../../../contract_case"
require_relative "validity"

class ValidityTest < Minitest::Test
  include Contracts::ContractCase

  BEFORE = "class ::Parcel\nend\n"
  SEEN = Contracts::Validity::SEEN

  def test_the_gem_gets_a_bool_and_the_nil_of_valid
    assert_equal({ "ActiveModel::Validations#valid?" => "(?untyped context) -> bool?", "ActiveModel::Validations#invalid?" => "(?untyped context) -> bool", "ActiveRecord::Validations#valid?" => "(?untyped context) -> bool?" },
      Contracts::Validity.gives.to_h { _1.values_at(:method, :type) })
  end

  def test_it_writes_nothing_on_the_sheets
    text, report = written("validity", text: BEFORE, sources: {}, seen: { given: SEEN })
    assert_equal BEFORE, text
    refute report.key?(:unresolved)
  end

  def test_nil_from_a_halted_validation_stops_the_run
    other = SEEN.merge("record" => SEEN.fetch("record").merge("a halt" => [nil, true]))
    assert_raises(RuntimeError) { written("validity", text: BEFORE, sources: {}, seen: { given: other }) }
  end
end
