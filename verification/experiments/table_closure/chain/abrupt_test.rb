# frozen_string_literal: true

require "minitest/autorun"
require_relative "abrupt"

class AbruptTest < Minitest::Test
  def answer(body, methods = "")
    scan = Chain::Abrupt.new.initialize_mode([:branch, :short_circuit] + Chain::Combination::RULES)
    tree = Prism.parse("class Shop; #{methods}; def price(flag); #{body}; end; end")
    assert tree.success?
    scan.scan(tree.value)
    scan.build
    scan.prune(scan.exits).close["m:::Shop#price"]
  end

  def test_raise_and_handler
    result = answer("if flag; raise; else; 1; end")
    assert_equal "::Integer", result.type
    assert_includes result.requires, :kernel_lookup
    assert_includes result.requires, :no_normal_return
    assert_nil answer("raise")
    assert_nil answer("if flag; raise; else; 1; end; rescue; false")
    assert_equal "false", answer("raise; rescue; false").type
  end

  def test_override_and_other_receiver
    assert_nil answer("if flag; raise; else; 1; end", "def raise = false")
    assert_nil answer("if flag; Other.raise; else; 1; end")
  end
end
