# frozen_string_literal: true

require "minitest/autorun"
require_relative "../../../contract_case"
require_relative "string_exclusion"

class StringExclusionTest < Minitest::Test
  include Contracts::ContractCase

  def test_string_method
    assert_equal [["String#exclude?", "(untyped string) ?{ (untyped) -> untyped } -> bool"]],
      Contracts::StringExclusion.gives.map { _1.values_at(:method, :type) }
  end

  def test_no_pipeline_signature
    text, report = written("string_exclusion", sources: {}, seen: { results: Contracts::StringExclusion::SEEN })
    assert_empty text
    refute report.key?(:unresolved)
  end

  def test_certificate
    assert_certificate("changed return" => { results: %w[true true false true] },
                       "missing call" => { results: %w[false true false] }) do |results: Contracts::StringExclusion::SEEN|
      certified("string_exclusion", report: { "observations" => { "results" => results } }, signatures: "")
    end
  end
end
