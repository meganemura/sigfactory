# frozen_string_literal: true

require "minitest/autorun"
require_relative "demand"

class PuzzleTest < Minitest::Test
  def test_cycle_with_and_without_an_entry
    g = Chain::Graph.new
    g.add(:a, :pass, source: :b)
    g.add(:b, :return, source: :a)
    p = Chain::Puzzle.new(g)
    assert_equal :feedback, p.reason(:a)
    assert_equal :empty, p.group(p.lower[:b])
    assert_equal :open, p.group(p.upper[:b])
    assert_equal 1, p.shrink(:a, "::String")[:single]
    g.add(:a, :write, literal: "nil")
    p = Chain::Puzzle.new(g)
    assert_equal ["nil"], p.labels(p.lower[:b])
    assert_equal :open, p.group(p.upper[:b])
    g.add(:b, :pass, stop: :unknown)
    p = Chain::Puzzle.new(g)
    assert_equal :mixed, p.reason(:a)
    assert_equal p.upper, p.lower
  end

  def test_reduction_is_not_resolution
    g = Chain::Graph.new
    g.add(:x, :pass, stop: :outside)
    g.add(:y, :write, source: :x)
    g.add(:y, :write, literal: "nil")
    p = Chain::Puzzle.new(g)
    cut = p.shrink(:x, "::String")
    assert_equal 1, cut[:reduced]
    assert_equal 0, cut[:single]
    assert_equal %w[nil ::String], p.labels(cut[:changed][:y])
    assert_equal p.solve(p.upper[:x], :x, p.mask("::String"))[:y], cut[:changed][:y]
  end

  def test_negative_lookup_does_not_eliminate_the_outside
    g = Chain::Graph.new
    g.add(:x, :pass, stop: :unknown)
    g.add(:y, :return, source: :x)
    p = Chain::Puzzle.new(g)
    mods = %w[NilClass TrueClass FalseClass Integer String Symbol].to_h do |name|
      [name, { "class" => true, "objects" => [name], "methods" => {} }]
    end
    a = Chain::Demand.new(p, { y: [:title] }, mods)
    assert_equal [:other], p.labels(a.components.first[:narrowed])
    assert_equal 1, a.measure(a.components)[:indirect]
    assert_equal 2, a.measure(a.components)[:other_only]
  end

  def test_uniform_model_can_fail
    g = Chain::Graph.new
    g.add(:x, :return, literal: "::String")
    g.add(:y, :return, literal: "::Integer")
    g.add(:z, :pass, source: :x)
    g.add(:z, :pass, source: :y)
    p = Chain::Puzzle.new(g)
    assert_equal :two_or_three, p.group(p.upper[:z])
    a = Chain::Demand.new(p, {}, {})
    assert_equal 3, a.measure(a.components)[:uniform_conflict]
  end
end
