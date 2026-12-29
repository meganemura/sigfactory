# frozen_string_literal: true

require "minitest/autorun"
require_relative "anchor_components"

class AnchorComponentsTest < Minitest::Test
  def test_unpaid_contract_bridges_transfers_but_not_result_calls
    g = Chain::Graph.new
    %w[x y].each { |id| g.add(id,:return,source:"contract") }
    g.add("z",:return,source:"contract",requires:[:free_result])
    row = [g,%w[x y z],Set["contract"],[],[]]
    assert_equal [1,2],Chain::AnchorComponents.widths(row,Set.new).sort
    assert_equal [1],Chain::AnchorComponents.widths(row,Set["x"])
  end
end
