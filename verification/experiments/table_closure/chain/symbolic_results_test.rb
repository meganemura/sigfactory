# frozen_string_literal: true

require "minitest/autorun"
require_relative "symbolic_results"

class SymbolicResultsTest < Minitest::Test
  def test_repeated_source_and_conversion
    g = Chain::Graph.new
    2.times { g.add("order",:pass,source:"price") }
    g.add("order",:return,literal:"nil")
    g.add("cart",:return,source:"order",requires:[:free_result])
    g.add("cart",:gate,source:"check")
    trace = Chain::SymbolicResults.new([g,[],Set["price"],Set["check"]],Set["price","check"])
    assert_equal Set[[:contract,"price"],[:literal,"nil"]],trace.terms("order")
    assert_equal :nullable,Chain::SymbolicResults.kind(trace.terms("order"))
    assert_equal Set[[:result,"cart",0]],trace.terms("cart")
    assert_equal :result,Chain::SymbolicResults.kind(trace.terms("cart"))
  end
end
