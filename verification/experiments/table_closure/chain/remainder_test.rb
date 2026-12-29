# frozen_string_literal: true

require "minitest/autorun"
require_relative "remainder"

class RemainderTest < Minitest::Test
  def test_joint_stops_and_label_blind_tie
    groups = { [:a] => { "m" => 2 }, [:b] => { "p" => 2 }, [:a, :c] => { "m" => 5 } }
    audit = { [:a] => { "m" => 1 }, [:b] => { "p" => 2 } }
    result = Chain::Remainder.envelope(groups, audit)
    assert_equal [0, [], [0, 0]], result[0]
    assert_equal [2, [], [1, 2]], result[1]
    assert_equal [7, [:a, :c], [1, 1]], result[2]
    assert_equal [9, [:a, :b, :c], [3, 3]], result[3]
  end

  def test_classification
    g = Chain::Graph.new
    g.add("m", :return, source: "m")
    assert_equal [:self_cycle], Chain::Remainder.reason("m", g.rows["m"], [])
    2.times { g.add("m", :return, stop: :receiver) }
    assert_equal [:receiver], Chain::Remainder.reason("m", g.rows["m"], [])
  end
end
