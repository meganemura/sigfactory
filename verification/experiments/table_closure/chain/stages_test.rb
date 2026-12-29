# frozen_string_literal: true

require "minitest/autorun"
require_relative "stages"

class StagesTest < Minitest::Test
  def test_early_return_propagates_only_after_coverage
    tree = Prism.parse("class Shop; def price(x); return x if x; nil; end; end")
    scan = Chain::Exits.new.initialize_mode([:branch, :short_circuit] + Chain::Combination::RULES)
    scan.scan(tree.value)
    scan.build
    before, after = [scan.graph, scan.exits].map do |g|
      args = Chain::Supports.stitch(g, [], {})
      f = Chain::Choices.new
      f.add(0, *args, writers: false, literals: true)
      Chain::Replay.verify([args], f)
      f
    end
    assert_equal before.population, after.population
    assert_empty before.ways
    assert_equal [0, 1], after.curves.first
    assert_equal 0, after.baseline
    assert_includes scan.exits.rows.fetch("m:::Shop#price").first.requires, :exit_coverage
  end
end
