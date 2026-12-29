# frozen_string_literal: true

require "minitest/autorun"
require_relative "constant_scopes"

class ConstantScopesTest < Minitest::Test
  def screen(body,shadow)
    scan = Chain::ConstantScopes.new
    scan.scan(Prism.parse(body).value)
    node = scan.defs.values.first.first
    modules = { "Branch::Store" => { "objects" => ["Branch::Store","Base"] },
                "Shop" => { "itself" => ["<Shop>"], "own" => { "price" => ["/app/shop.rb",1,"price"] } },
                shadow => {} }
    scan.screen(node,node.body.body.last,modules)
  end

  def test_nesting_is_not_a_namespace_prefix
    compact = "class Branch::Store; def sell; Shop.price; end; end"
    nested = "module Branch; class Store; def sell; Shop.price; end; end; end"
    assert_equal :app, screen(compact,"Branch::Shop")
    assert_equal :lexical, screen(nested,"Branch::Shop")
    assert_equal :ancestor, screen(compact,"Base::Shop")
    assert_equal :app, screen(nested,"Other::Shop")
  end
end
