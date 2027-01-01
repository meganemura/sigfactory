# frozen_string_literal: true

require "minitest/autorun"
require_relative "../../../contract_case"
require_relative "equality_assertions"

class EqualityAssertionsTest < Minitest::Test
  include Contracts::ContractCase

  def test_only_rails_test_cases_get_the_member
    row = Contracts::EqualityAssertions.gives.fetch(0)
    assert_equal "%{test_case}#assert_equal", row.fetch(:method)
    assert_equal "(top, top, ?(::String | ::Symbol | nil | ^() -> ::String)) -> true", row.fetch(:type)
    assert_equal ["Minitest::Assertions#assert"], row.fetch(:calls)
    text, report = written("equality_assertions", text: "", sources: {}, seen: { ends: Contracts::EqualityAssertions::SEEN })
    assert_empty text
    refute report.key?(:unresolved)
  end
end
