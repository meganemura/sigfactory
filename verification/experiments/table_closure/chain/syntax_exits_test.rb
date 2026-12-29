# frozen_string_literal: true

require "minitest/autorun"
require_relative "syntax_exits"

class SyntaxExitsTest < Minitest::Test
  def screen(body)
    tree = Prism.parse("def price(cart); #{body}; end")
    assert tree.success?
    Chain::SyntaxExits.screen(tree.value.statements.body.first)
  end

  def test_assignment_uses_rhs_but_early_return_survives
    assert_equal [:scalar,true],screen("cart.price = 1")
    assert_equal [:send,true],screen("return lookup if cart; cart.price = 1")
    assert_equal [:send,true],screen("cart.price = lookup")
    assert_equal [:container,false],screen("case cart; when 1 then [lookup]; end")
    assert_equal [:scalar,false],screen("cart.each { return false }; true")
    assert_equal [:send,false],screen("cart.each { return lookup }; true")
  end
end
