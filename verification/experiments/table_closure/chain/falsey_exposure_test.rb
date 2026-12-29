# frozen_string_literal: true

require "minitest/autorun"
require_relative "falsey_exposure"

class FalseyExposureTest < Minitest::Test
  def risk(type,token: 1,outer: [])
    graph = Chain::Graph.new
    graph.add("x",:return,stop: :receiver,requires: outer + [:keep_falsey,[:lhs,1]])
    graph.add("x",:return,literal: type,requires: [[:rhs,token]])
    table = Chain::ShortGuard.new([graph,["x"],[],[],Set[]]).solve
    Chain::FalseyExposure.risk(graph.rows["x"],table,"x")
  end

  def test_matching_branches_and_outer_filter
    assert_equal %w[false nil], risk("::String")
    assert_equal ["false"], risk("nil")
    assert_equal ["nil"], risk("bool")
    assert_nil risk("::String",token: 2)
    assert_nil risk("::String",outer: [:keep_truthy])
  end
end
