# frozen_string_literal: true

require "minitest/autorun"
require_relative "binding"

class BindingTest < Minitest::Test
  def scan(calls)
    tree = Prism.parse(<<~RUBY).value
      class Shop
        def price(x = 1, factor: 2) = nil
        def run(v)
          #{calls}
          nil
        end
      end
    RUBY
    scan = Chain::Binding.new.initialize_mode([:branch, :short_circuit] + Chain::Combination::RULES)
    scan.scan(tree)
    scan.build
    scan
  end

  def test_presence
    mixed = scan("price; price(nil, factor: 3)")
    assert_equal 1, mixed.report[:nil_actual]
    assert_equal 1, mixed.replay({})[:gained]
    assert_equal 2, scan("price; price(4, factor: 3)").replay({})[:gained]
    assert_equal 0, scan("price(nil, factor: nil); price").replay({})[:gained]
  end

  def test_incomplete_or_dynamic
    assert_equal 0, scan("").replay({})[:gained]
    assert_equal 0, scan("price; price(**v)").replay({})[:gained]
    assert_equal 0, scan("price; price(*v)").replay({})[:gained]
    assert_equal 0, scan("price; price(unknown: 1)").replay({})[:gained]
  end

  def test_forwarded_argument
    result = scan("price(v)").replay({"p:::Shop#run(v)" => [:typed, "::Integer"]})
    assert_equal 1, result[:gained]
    assert_equal 1, result[:restored][:following]
  end

  def test_two_independent_inputs_needed
    tree = Prism.parse(<<~RUBY).value
      class Shop
        def price(value = 0) = nil
        def run(x, y)
          price(x)
          price(y)
          nil
        end
      end
    RUBY
    scan = Chain::Binding.new.initialize_mode([:branch, :short_circuit] + Chain::Combination::RULES)
    scan.scan(tree)
    scan.build
    ref = %w[x y].to_h { |name| ["p:::Shop#run(#{name})", [:typed, "::Integer"]] }
    paired = scan.replay(ref)[:paired]
    assert_equal 0, paired[:extra]
    assert_equal 1, paired[:added]
    assert_equal({2 => 1}, paired[:joint])
    ref["p:::Shop#run(y)"] = [:typed, "::String"]
    assert_equal 0, scan.replay(ref)[:paired][:added]
  end
end
