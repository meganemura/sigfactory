# frozen_string_literal: true

require "minitest/autorun"
require_relative "paid_curve"

class PaidCurveTest < Minitest::Test
  def test_review_sharing_is_local_to_an_app
    g = Chain::Graph.new
    g.add("x", :input, stop: :outside)
    calls = %w[a b].to_h do |id|
      g.add(id, :pass, stop: :receiver)
      [id, [["x", "last", nil, nil, 0, ["last"]]]]
    end
    run = [nil, nil, g, %w[a b], Set["x"], calls, []]
    [false, true].each do |shared|
      f = Chain::PaidCurve.new([run, run], shared)
      solver = Chain::Residual.new(f.ways)
      states = solver.ranges
      assert_equal(shared ? 2 : 1, states[2].gain)
      assert_equal(shared ? 4 : 6, states.index { _1.gain == 4 })
      states.each { |s| f.check(solver.selected(s), s.gain) }
      assert_empty f.order(1)
    end
  end
end
