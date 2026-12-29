# frozen_string_literal: true

require "minitest/autorun"
require_relative "through_chain"

class ThroughChainTest < Minitest::Test
  def resolve(body)
    tree = Prism.parse("class Shop; #{body}; end; class Order; has_many :items; end").value
    modules = {}
    { "Shop" => %w[items orders], "Order" => %w[items], "Item" => [] }.each do |name, keys|
      owner = "#{name}::GeneratedAssociationMethods"
      modules[name] = { "class" => true, "objects" => [name, owner, "ActiveRecord::Base"], "methods" => {} }
      modules[owner] = { "methods" => keys.to_h { [_1, []] } }
    end
    Chain::ThroughChain.new(tree, modules).resolve("Shop", "items")
  end

  def test_graph
    assert_equal "Item", resolve("has_many :items, through: :orders; has_many :orders")
    assert_equal :cycle, resolve("has_many :items, through: :orders; has_many :orders, through: :items")
    assert_equal :missing, resolve("has_many :items, through: :orders")
    assert_equal :extension, resolve("has_many :items, through: :orders; has_many :orders do; end")
  end

  def test_initializer
    rules = ->(body) { Chain::ThroughChain.inflections(Prism.parse("ActiveSupport::Inflector.inflections(:en) do |i|; #{body}; end").value) }
    assert_equal({ "mouse" => "mice" }, rules.call('i.irregular "mouse", "mice"'))
    assert_empty rules.call('i.irregular "mouse", dynamic')
    assert_empty rules.call('i.irregular "mouse", "mice"; i.irregular "mouse", "others"')
  end
end
