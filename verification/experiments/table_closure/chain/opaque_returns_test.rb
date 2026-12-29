# frozen_string_literal: true

require "minitest/autorun"
require_relative "opaque_returns"

class OpaqueReturnsTest < Minitest::Test
  def test_structural_closure_and_literal_evidence_are_independent
    scan = Chain::Source.new
    row = [:app,["::Shop",false,"cart"]]
    id = scan.method_id(row.last)
    raw = Struct.new(:values).new({})
    assert_equal [:app,:outside], Chain::OpaqueReturns.state(row,scan,Set[id],Set[],raw)
    raw.values[id] = Set[]
    assert_equal [:app,:paid,0], Chain::OpaqueReturns.state(row,scan,Set[id],Set[],raw)
    raw.values[id] << "nil"
    assert_equal [:app,:open,1], Chain::OpaqueReturns.state(row,scan,Set[],Set[],raw)
  end
end
