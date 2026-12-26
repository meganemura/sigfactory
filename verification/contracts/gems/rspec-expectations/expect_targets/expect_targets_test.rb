# frozen_string_literal: true

# Synthetic project evidence checks the contract without loading RSpec.
require "minitest/autorun"
require_relative "../../../contract_case"
require_relative "expect_targets"
require_relative "../../../../pipeline/chain"

class ExpectTargetsTest < Minitest::Test
  include Contracts::ContractCase

  SEEN = Contracts::ExpectTargets::SEEN
  SOURCES = %w[syntax expectation_target].to_h do |file|
    ["lib/rspec/expectations/#{file}.rb", { gem: "rspec-expectations-0.0.0", sha256: "0" * 64 }]
  end.freeze

  def test_target_overloads
    text, report = written("expect_targets", text: "", sources: SOURCES, seen: { targets: SEEN })
    assert_empty text
    assert_equal 1, Contracts::ExpectTargets.probe(text, report.merge(written: true))
  end

  def test_missing_branch
    assert_raises(RuntimeError) { written("expect_targets", text: "", sources: SOURCES, seen: { targets: SEEN.take(3) }) }
  end
end
