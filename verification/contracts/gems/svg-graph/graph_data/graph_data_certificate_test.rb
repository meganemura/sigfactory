# frozen_string_literal: true

# Lean holds what the conformance saw to the model of what add_data gives.
# Each change below breaks one row, and Lean refuses it.

require "minitest/autorun"
require_relative "../../../contract_case"
require_relative "graph_data"

class GraphDataCertificateTest < Minitest::Test
  include Contracts::ContractCase

  def report(**changed)
    { "observations" => Contracts::GraphData::SEEN.merge(changed.transform_keys(&:to_s)) }
  end

  def test_lean_holds_the_rows_to_the_model_and_each_change_is_refused
    assert_certificate(
      "an empty set that gives the list" => { plot: [1, 2, 2, 1] },
      "a series that gives nil for a set" => { series: [nil, 2, nil, 1] }
    ) { |**changed| certified("graph_data", report: report(**changed), signatures: "") }
  end
end
