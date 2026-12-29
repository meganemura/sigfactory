# frozen_string_literal: true

require "minitest/autorun"
require_relative "explicit_ceiling"

class ExplicitCeilingTest < Minitest::Test
  def test_literal_must_belong_to_matched_site
    labels = [[:different,"String"],[:match,:unknown],[:match,:omitted]]
    assert_equal :unknown,Chain::ExplicitCeiling.category(3,labels)
    assert_equal :literal,Chain::ExplicitCeiling.category(4,labels + [[:match,"Integer"]])
    assert_equal :omitted,Chain::ExplicitCeiling.category(1,[[:match,:omitted]])
    assert_equal :unsupported,Chain::ExplicitCeiling.category(1,[])
  end

  def test_explicit_nil_survives_both_binders
    ["price=1","price=1,*items"].each do |form|
      params = Prism.parse("def total(#{form}); end").value.statements.body.first.parameters
      call = ->(src) { Chain::ExplicitCeiling.bind(params,Prism.parse(src).value.statements.body.first) }
      assert_nil call.call("total").fetch(:price)
      assert_instance_of Prism::NilNode,call.call("total(nil)").fetch(:price)
    end
  end
end
