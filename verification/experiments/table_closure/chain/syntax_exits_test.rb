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

  def test_expanded_alternatives
    expanded = lambda do |body|
      tree = Prism.parse("def price; #{body}; end")
      assert tree.success?
      Chain::SyntaxExits.screen(tree.value.statements.body.first,detail: :expanded)
    end
    assert_equal [:other,:previous_value,:send],expanded.call("@price ||= lookup")
    assert_equal [:other,:send],expanded.call("price || 1")
    assert_equal [:other],expanded.call("lookup; rescue; 2; else; 3; ensure; cleanup")
    assert_equal [:other,:send],expanded.call("1; rescue; lookup; ensure; 3")
    assert_equal [:send,false],expanded.call("1; ensure; return lookup")
  end

  def test_count_occurrences_not_visits_or_selectors
    sites = lambda do |body|
      tree = Prism.parse("def price; #{body}; end")
      assert tree.success?
      Chain::SyntaxExits.screen(tree.value.statements.body.first,detail: :sites)
    end
    assert_equal [:visible,1,1],sites.call("return lookup")
    assert_equal [:hidden,2,1],sites.call("cart.price || order.price")
    assert_equal [:hidden,2,2],sites.call("price; rescue; fallback; ensure; cleanup")
    assert_equal [:remaining],sites.call("@price ||= lookup")
    assert_equal [:hidden,1,1],sites.call("cart.price(lookup) || 1")
  end
end
