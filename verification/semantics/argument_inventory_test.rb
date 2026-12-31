# frozen_string_literal: true

require "minitest/autorun"
require_relative "argument_inventory"

class ArgumentInventoryTest < Minitest::Test
  SHOP = "class Cart; def add(count); count; end; end"
  GIVEN = ["H_all_callers_covered:add"].freeze

  def test_only_unrelated_literal_aliases_and_super_are_skipped
    other = "class Label; def title; super; end; alias caption title; end"
    assert_equal "::Integer", answer("cart.add(1); #{other}")[:conditional]
    assert_equal "indirect dispatch", answer("cart.add(1); items.each(&:add)")[:refused]
    assert_equal "indirect dispatch", answer("cart.add(1)", "def add(n); super; end")[:refused]
    assert_equal "indirect dispatch", answer("cart.add(1); alias add total")[:refused]
  end


  def answer(calls, definition = SHOP, hypotheses: GIVEN)
    ArgumentInventory.compare({ "cart.rb" => definition, "shop.rb" => calls }, :add, hypotheses:)
  end

  def test_explicit_coverage
    calls = "cart.add(1)\nother.add(2)"
    assert_equal "caller coverage unconfirmed", answer(calls, hypotheses: [])[:refused]
    result = answer(calls)
    assert_equal "::Integer", result[:conditional]
    assert_equal GIVEN.first, result[:premise]
    assert_equal [["shop.rb", 1, 0], ["shop.rb", 2, 0]], result[:sites]
  end

  def test_unknown_or_conflicting_calls
    ["", "def", "cart.add(1); other.add(nil)", "cart.add(*xs)", "cart.add(x: 1)",
     "cart.add(1,2)", "cart.add(1) {}", "cart.add(x)", "cart.add(1); cart.add"].each do |source|
      assert answer(source)[:refused], source
    end
  end

  def test_visible_indirect_dispatch_overrides_coverage_claim
    ["cart.send(:add, nil)", "cart.public_send(name, nil)", "cart.method(:add).call(nil)",
     "class Cart; alias insert add; end; cart.insert(nil)"].each do |source|
      assert_equal "indirect dispatch", answer("cart.add(1); #{source}")[:refused]
    end
  end

  def test_unsupported_definitions
    [SHOP + "; " + SHOP, "def add(x=1); end", "def add(x, **kw); end",
     "def self.add(x); end", "def add((x,y)); end"].each do |source|
      assert answer("cart.add(7)", source)[:refused], source
    end
  end

  def test_direct_argument_write_only
    result = answer("cart.add(1)", "def add(n); @count = n; end")
    assert_equal ["cart.rb", 1, "@count"], result[:direct_write]
    assert_equal "::Integer", result[:conditional]
    ["n = nil; @count = n", "@count = other", "@count ||= n", "@count = n.to_s",
     "@count = n if n", "run { |n| @count = n }", "begin; @count = n; ensure; n = nil; end"].each do |body|
      refute answer("cart.add(1)", "def add(n); #{body}; end").key?(:direct_write), body
    end
    refute answer("cart.add(1)", "def add(n); @count = n; end", hypotheses: []).key?(:direct_write)
  end
end
