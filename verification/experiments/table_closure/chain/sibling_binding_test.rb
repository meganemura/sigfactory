# frozen_string_literal: true

require "minitest/autorun"
require_relative "sibling_binding"

class SiblingBindingTest < Minitest::Test
  def bind(form,actual)
    params = Prism.parse("def total(#{form}); end").value.statements.body.first.parameters
    call = Prism.parse(actual).value.statements.body.first
    Chain::SiblingBinding.bind(params,call)&.transform_values { |n| n&.slice }
  end

  def test_fixed_positions_and_keyword_residue
    assert_equal({price: "1", tax: nil},bind("price,*items,tax: 0,**opts,&block","total(1,2,fee: 3) {}"))
    assert_equal({price: "1", tax: "nil"},bind("price,tax=0,*items","total(1,nil,2)"))
    assert_nil bind("price,*items","total(*items)")
    assert_nil bind("price,**opts","total(1,**opts)")
    assert_nil bind("price,*items,last","total(1,2)")
    assert_nil bind("price,&block","total(1,2)")
    assert_nil bind("price,tax:,**opts","total(1,fee: 1)")
  end
end
