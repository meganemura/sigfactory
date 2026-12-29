# frozen_string_literal: true

require "minitest/autorun"
require_relative "intermediate_rows"

class IntermediateRowsTest < Minitest::Test
  def test_only_same_occurrence_in_another_surviving_row_counts
    scan = Chain::IntermediateRows.new
    call,other = Prism.parse("cart.price; cart.price").value.statements.body
    scan.instance_variable_set(:@outputs,{}.compare_by_identity.merge(call=>Set["price"]))
    rows = {"price"=>[]}
    assert_equal :unknown, scan.status(nil,"order",rows)
    assert_equal :inline, scan.status(other,"order",rows)
    assert_equal :not_independent, scan.status(call,"price",rows)
    assert_equal :not_independent, scan.status(call,"order",{})
    assert_equal :independent, scan.status(call,"order",rows)
  end
end
