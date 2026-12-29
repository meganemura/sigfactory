# frozen_string_literal: true

require "minitest/autorun"
require_relative "actual_origins"

class ActualOriginsTest < Minitest::Test
  def rows(body)
    scan = Chain::ActualOrigins.new
    scan.scan(Prism.parse("class Shop; def sell(x, y: 1); end; def run(item); #{body}; end; end").value)
    graph = Chain::Graph.new
    %i[x y].each { |name| graph.add(scan.parameter_id(scan.defs.keys.first,name),:arg,stop: :parameter_shape) }
    scan.candidates(graph).values
  end

  def test_charge_per_candidate_site
    pair = rows("other.sell(item)")
    assert_equal [:local,:literal], pair.map(&:first)
    assert_equal 1, pair.map(&:last).reduce(:|).size
    calls = rows("other.sell(@item); other.sell(price)")
    assert_equal [:mixed,:literal], calls.map(&:first)
    assert_equal 2, calls.map(&:last).reduce(:|).size
  end
end
