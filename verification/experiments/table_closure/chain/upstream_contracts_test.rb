# frozen_string_literal: true

require "minitest/autorun"
require_relative "upstream_contracts"

class UpstreamContractsTest < Minitest::Test
  def test_stop_at_known
    graph = Chain::Graph.new
    graph.add(:external,:contract,stop: :outside)
    graph.add(:field,:write,source: :external)
    graph.add(:result,:return,source: :field)
    model = Chain::Minimum.new(graph)
    assert_equal :direct, Chain::UpstreamContracts.route(:external,model,Set.new,Set[:external])
    assert_equal :upstream, Chain::UpstreamContracts.route(:result,model,Set.new,Set[:external])
    assert_equal :outside, Chain::UpstreamContracts.route(:result,model,Set[:field],Set[:external])
  end
end
