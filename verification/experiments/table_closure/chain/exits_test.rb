# frozen_string_literal: true

require "minitest/autorun"
require_relative "exits"

class ExitsTest < Minitest::Test
  def scan(body)
    tree = Prism.parse("class Shop; def price(flag); #{body}; end; end")
    assert tree.success?
    source = Chain::Exits.new.initialize_mode([:branch, :short_circuit] + Chain::Combination::RULES)
    source.scan(tree.value)
    source.build
    source.exits
  end

  def answer(body)
    scan(body).close["m:::Shop#price"]
  end

  def test_early_and_implicit_nil
    assert_equal "::Integer", answer("return 1 if flag; 2").type
    assert_nil answer("return 1 if flag")
    assert_nil answer("return if flag; 2")
    assert_nil answer("return 1 if flag; false")
  end

  def test_rescue_and_else
    assert_includes answer("1; rescue; 2").requires, :rescue_coverage
    assert_nil answer("1; rescue; false")
    assert_nil answer("1; rescue; nil; rescue; 3")
    assert_equal "::Integer", answer("false; rescue; 2; else; 1").type
    assert_nil answer("return false if flag; 1; rescue; 2; else; 1")
  end

  def test_unhandled_exits_stay_blocked
    ["1; ensure; return false", "each { return false }; 1", "return 1, 2"].each do |body|
      assert_equal :control_flow, scan(body).rows.fetch("m:::Shop#price").first.stop
    end
  end
end
