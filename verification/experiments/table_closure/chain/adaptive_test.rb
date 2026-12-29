# frozen_string_literal: true

require "minitest/autorun"
require_relative "adaptive"

class AdaptiveTest < Minitest::Test
  def test_residual_proof_and_direct_choice_penalty
    f = Chain::Adaptive.new([], false)
    f.ways.merge!(a: [Set[:x]], b: [Set[:a, :y], Set[:x, :y]], c: [Set[:x, :y]])
    assert_equal [1, [:y]], f.proposal([], { a: [Set[:x]], b: [Set[:a]], c: [Set[:y]] }, Set[:x], :full)
    assert_equal [2, [:y]], f.proposal([], f.ways, Set[:x], :full)
    assert_equal [:x], f.order(:full).take(1)
    assert_equal 3, f.score(f.ways, f.order(:full).to_set)
  end

  def test_limit_on_remaining_inputs
    f = Chain::Adaptive.new([], false)
    f.ways[:a] = [Set[:x, :y, :z]]
    assert_empty f.order(2)
    assert_equal %i[x y z], f.order(2, first: :x)
    assert_equal %i[x y z], f.order(:full)
  end
end
