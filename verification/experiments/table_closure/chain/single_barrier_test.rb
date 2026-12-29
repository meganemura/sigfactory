# frozen_string_literal: true

require "minitest/autorun"
require_relative "single_barrier"

class SingleBarrierTest < Minitest::Test
  def test_paid_inputs_must_not_depend_on_deciding_target
    g = Chain::Graph.new
    %w[a b c d e].each { |id| g.add(id,:return,stop: :unknown) }
    g.add("b",:return,literal: "nil")
    g.add("c",:return,source: "a")
    g.add("d",:return,source: "helper")
    g.add("helper",:read,source: "d")
    g.add("e",:return,stop: :unknown)
    row = [g,%w[a b c d e],Set.new,Set.new,[]]
    expected = { "a" => [:alone,:unknown], "b" => [:base,:unknown], "c" => [:paid,:unknown] }
    assert_equal expected, Chain::SingleBarrier.classify(row,%w[a d])
    assert_equal expected.except("c"), Chain::SingleBarrier.classify(row,[])
  end
end
