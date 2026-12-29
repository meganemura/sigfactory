# frozen_string_literal: true

require "minitest/autorun"
require_relative "evidence_floor"

class EvidenceFloorTest < Minitest::Test
  def test_do_not_count_a_blocked_gate_twice
    g = Chain::Graph.new
    g.add("a",:return,stop: :receiver)
    g.add("a",:gate,source: "fee")
    g.add("a",:read,source: "contract")
    %w[b c].each { |id| g.add(id,:read,source: "contract") }
    g.add("d",:gate,source: "fee")
    g.add("e",:read,source: "b")
    data = [[g,%w[a b c d e],Set["contract"],Set["fee"],[],{}]] * 2
    cells, sizes = Chain::EvidenceFloor.counts(data)
    assert_equal [1,1,2,2], sizes.sort
    bounds = Chain::EvidenceFloor.bounds(cells,sizes)
    assert_equal 2, bounds[:overlap]
    assert_equal 4, bounds[:unchanged_max]
    assert_equal 5, bounds[:changed_min]
  end
end
