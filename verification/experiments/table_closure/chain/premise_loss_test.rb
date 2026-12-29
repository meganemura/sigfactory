# frozen_string_literal: true

require "minitest/autorun"
require_relative "premise_loss"

class PremiseLossTest < Minitest::Test
  def test_paid_boundary
    g = Chain::Graph.new
    g.add(:x,:write,literal: "nil",requires: [:after_initialization])
    g.add(:y,:read,source: :x)
    g.add(:z,:read,source: :y)
    g.add(:w,:read,source: :y,requires: [:after_initialization])
    cuts = Chain::PremiseLoss.losses(g,Set[:y])
    assert_equal Set[:x,:w], cuts[:after_initialization]
    assert_equal Set[:x,:y,:z,:w], Chain::PremiseLoss.losses(g,Set.new)[:base_init_only]
  end
end
