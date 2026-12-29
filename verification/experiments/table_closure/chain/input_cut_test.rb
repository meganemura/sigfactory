# frozen_string_literal: true

require "minitest/autorun"
require_relative "input_cut"

class InputCutTest < Minitest::Test
  def test_prepaid_helpers_and_cycles
    g = Chain::Graph.new
    g.add("ext", :contract, stop: :outside)
    g.add("hidden", :pass, source: "ext")
    g.add("a", :pass, source: "hidden")
    g.add("b", :pass, source: "unavailable")
    g.add("c", :pass, source: "d")
    g.add("d", :pass, source: "c")
    g.add("e", :pass, source: "e")
    result, reasons, = Chain::InputCut.audit([g, [], %w[a b c d e], Set["ext"], {}])
    assert_equal [[:unavailable]], reasons
    assert_equal 1, result[:structural_base]
    assert_equal 2, result[:cyclic_groups]
    assert_equal 3, result[:lower]
    assert_equal result[:lower], result[:upper]
  end

  def test_stopped_helper_is_not_a_free_decision
    g = Chain::Graph.new
    g.add("helper", :pass, stop: :unseen)
    g.add("a", :pass, source: "helper")
    g.add("b", :pass, source: "helper")
    result, = Chain::InputCut.audit([g, [], %w[a b], Set.new, {}])
    assert_equal 2, result[:forced]
  end
end
