# frozen_string_literal: true

require "minitest/autorun"
require_relative "receivers"

class ReceiversTest < Minitest::Test
  def test_scopes_and_nested_expressions
    scan = Chain::Receivers.new.initialize_mode([:branch, :short_circuit] + Chain::Combination::RULES)
    scan.scan(Prism.parse(<<~RUBY).value)
      class Shop
        def a = items.first.price
        def b = self.amount = items.count
        def self.c = items.label
        def d(x) = x.name || x.label
      end
    RUBY
    scan.build
    result = scan.profile({})
    assert_equal({families: 1, uses: 2, released: 2, saved: 1}, result[:implicit][:optimal])
    assert_equal 4, result[:targets]
    assert_equal 5, result[:uses]
    assert_equal({groups: 2, shared: 1, targets: 2, max: 2}, result[:contracts][:implicit])
    assert_equal 1, result[:grouped][:parameter][:distinct_messages]
    assert_equal 0, result[:grouped][:parameter][:distinct_targets]
  end

  def test_joint_coverage_requires_every_stopped_edge
    scan = Chain::Receivers.new.initialize_mode([:branch, :short_circuit] + Chain::Combination::RULES)
    scan.scan(Prism.parse(<<~RUBY).value)
      class Shop
        def a = items.price || stock.price
        def b = items.count || stock.count
        def c = items.label || stock.label
        def d = items.label || external
        def e = items(1).price
      end
    RUBY
    scan.build
    result = scan.profile({})[:implicit]
    assert_equal 1, result[:excluded]
    assert_equal({families: 2, uses: 7, released: 3, saved: 1}, result[:optimal])
  end
end
