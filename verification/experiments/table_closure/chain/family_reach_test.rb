# frozen_string_literal: true

require "minitest/autorun"
require_relative "family_reach"

class FamilyReachTest < Minitest::Test
  def test_joint_requirements_do_not_count_as_single_family_gains
    graph = Chain::Graph.new
    graph.add("input",:pass,stop: :unknown_value)
    graph.add("input",:gate,source: "fee")
    graph.add("fee",:review,stop: :outside)
    graph.add("result",:return,source: "input")
    row = [graph,%w[input result],Set[],Set["fee"],Set[]]
    reach = ->(*kinds) { Chain::FamilyReach.reach(row,Set[],kinds) }
    assert_empty reach.call(:entry,:other).first
    assert_empty reach.call(:reviews).first
    assert_equal [Set["input","result"],Set["input"]], reach.call(:entry,:reviews)
    assert_empty reach.call.first
  end
end
