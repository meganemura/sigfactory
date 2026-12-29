# frozen_string_literal: true

require "minitest/autorun"
require_relative "through_yield"

class ThroughYieldTest < Minitest::Test
  def boolean?(body)
    method = Prism.parse("def visible; #{body}; true; end").value.statements.body.first
    Chain::ThroughYield.boolean_exits?(method)
  end

  def test_nonlocal_return
    assert boolean?("items.each { |item| return false if item.hidden? }")
    refute boolean?("items.each { |item| return item if item.hidden? }")
    refute boolean?("return if empty?")
    refute boolean?("items.map(&:price)")
  end

  def test_symbol_dispatch
    scan = Chain::ThroughYield.new
    scan.scan(Prism.parse("class Shop; def prices; items.map(&:price); end; end").value)
    owner = "Item::GeneratedAttributeMethods"
    modules = {
      "Item::ActiveRecord_Associations_CollectionProxy" => { "objects" => ["Enumerable"] },
      "Enumerable" => { "methods" => { "map" => [] } },
      "Item" => { "objects" => [owner] },
      owner => { "methods" => { "price" => [] } }
    }
    result = scan.yield_paths({ ["Shop", "items"] => "Item" }, modules, {})
    assert_equal({ [:lexical, :attribute] => 1 }, result[:roles])
    assert_equal({ tail: 1 }, result[:exits])
  end
end
