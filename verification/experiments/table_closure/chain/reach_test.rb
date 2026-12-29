# frozen_string_literal: true

require "minitest/autorun"
require_relative "context"

class ReachTest < Minitest::Test
  def test_budget_bounds
    keys = %i[a b c]
    512.times do |mask|
      graph = Chain::Graph.new
      keys.each { graph.add(_1, :pass, stop: :outside) }
      keys.product(keys).each_with_index do |(x, y), i|
        graph.add(y, :pass, source: x) if mask[i] == 1
      end
      model = Chain::Reach.new(graph)
      sets = keys.to_h { [_1, model.following(_1)] }
      (0..3).each do |n|
        exact = keys.combination(n).map do |chosen|
          (chosen.reduce(Set.new) { |all, key| all | sets.fetch(key) } - chosen).size
        end.max
        lower, upper = model.coverage(sets, n)
        assert_operator lower, :<=, exact
        assert_operator upper, :>=, exact
      end
    end
  end

  def test_mentions_do_not_change_the_graph
    scan = Chain::Context.new
    scan.scan(Prism.parse("class Shop; def label(x) = x.title; end").value)
    graph = scan.build
    assert_equal 0, Chain::Reach.new(graph).measure[:reachable]
    assert_equal 1, Chain::Reach.new(graph, extra: scan.mentions(:tail)).measure[:reachable]
    assert_empty graph.close({"p:::Shop#label(x)" => "::String"}).keys.grep(/^m:/)
  end
end
