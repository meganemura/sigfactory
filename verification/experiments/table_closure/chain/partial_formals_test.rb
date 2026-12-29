# frozen_string_literal: true

require "minitest/autorun"
require_relative "partial_formals"

class PartialFormalsTest < Minitest::Test
  def test_bind_before_splat_but_not_after_or_through_keyword_override
    params = Prism.parse("def sell(x,y,*rest,price:,**kw); end").value.statements.body.first.parameters
    call = Prism.parse("sell(1,*xs,price: 2,**opts)").value.statements.body.first
    assert_equal "1",Chain::PartialFormals.actual(params,params.requireds.first,call).slice
    assert_nil Chain::PartialFormals.actual(params,params.requireds.last,call)
    assert_nil Chain::PartialFormals.actual(params,params.keywords.first,call)
  end
end
