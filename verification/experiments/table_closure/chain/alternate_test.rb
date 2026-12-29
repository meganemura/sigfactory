# frozen_string_literal: true

require "minitest/autorun"
require_relative "alternate"

class AlternateTest < Minitest::Test
  def route(body)
    scan = Chain::Alternate.new
    tree = Prism.parse("class Shop; def buy(item); #{body}; end; end").value
    scan.scan(tree)
    read = ResponseRoute.nodes(tree).grep(Prism::LocalVariableReadNode).first
    scan.forwarded(read, scan.defs.keys.first)
  end

  def test_shadow_and_mutation
    assert route("orders.each { sell(item) }")
    assert_nil route("orders.each { |item| sell(item) }")
    assert_nil route("item = other; sell(item)")
  end

  def test_callback
    tree = Prism.parse("class Shop; belongs_to :item; validate { sell(item) }; end").value
    owner = "Shop::GeneratedAssociationMethods"
    modules = { "Shop" => { "objects" => ["Shop", owner], "methods" => {} },
                owner => { "methods" => { "item" => ["/gems/shop.rb", 1, "item"] } } }
    assert_equal [true], Chain::Alternate.associations(tree, modules).values
    modules["Shop"]["methods"]["item"] = ["shop.rb", 2, "item"]
    assert_equal [false], Chain::Alternate.associations(tree, modules).values
  end
end
