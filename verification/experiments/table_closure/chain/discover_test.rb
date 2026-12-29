# frozen_string_literal: true

require "minitest/autorun"
require_relative "discover"

class DiscoverTest < Minitest::Test
  def test_rank_without_labels_and_retract
    g = Chain::Graph.new
    writers = %w[Shop Market Sale].map { "v:::#{_1}@price" }
    writers.each { g.add(_1, :write, stop: :outside) }
    g.add("v:::Basket@price", :write, stop: :no_visible_write)
    g.add("p", :pass, source: "v:::Basket@price")
    g.add("m", :return, source: "p")
    g.add("loop", :return, source: "loop")
    g.add("blocked", :pass, source: "p")
    g.add("blocked", :pass, stop: :unknown)
    modules = { "Basket" => { "objects" => %w[Basket Shop Market Sale] } }
    assert_equal [[writers.to_set, %w[p m]]], Chain::Discover.rank(g, modules)
    writers.each { |key| assert_empty Chain::Discover.replay(g, modules, writers.to_set - [key]) }
  end

  def test_backbone_by_excluding_a_label
    # Exactly one of two sources supplies the result. Both branches
    # imply String. Neither individual guard is a forward fact.
    solve = lambda do |allow_other|
      [true, false].repeated_permutation(3).select do |left, right, string|
        (left ^ right) && (!left || string) && (allow_other || !right || string)
      end
    end
    models = solve.call(false)
    refute_empty models
    assert_equal [2], (0..2).reject { |i| models.any? { |row| row[i] != models.first[i] } }
    assert models.first.last
    assert_includes solve.call(true), [false, true, false]
  end
end
