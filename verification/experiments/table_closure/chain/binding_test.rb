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
end
