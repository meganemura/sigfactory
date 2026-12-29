# frozen_string_literal: true

# Synthetic project evidence checks the contract without loading RSpec.
require "minitest/autorun"
require_relative "../../../contract_case"
require_relative "mock_targets"
require_relative "../../../../pipeline/chain"

class MockTargetsTest < Minitest::Test
  include Contracts::ContractCase

  SEEN = Contracts::MockTargets::SEEN
  SOURCES = %w[syntax].to_h do |file|
    ["lib/rspec/mocks/#{file}.rb", { gem: "rspec-mocks-0.0.0", sha256: "0" * 64 }]
  end.freeze

  def test_single_argument_constructors
    text, report = written("mock_targets", text: "", sources: SOURCES, seen: { targets: SEEN })
    assert_empty text
    assert_equal 3, Contracts::MockTargets.probe(text, report.merge(written: true))
  end

  def test_missing_branch
    assert_raises(RuntimeError) { written("mock_targets", text: "", sources: SOURCES, seen: { targets: SEEN.take(3) }) }
  end
end
