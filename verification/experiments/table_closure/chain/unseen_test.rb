# frozen_string_literal: true

require "minitest/autorun"
require_relative "unseen"

class UnseenTest < Minitest::Test
  def classify(extra = "", type = "::Shop")
    scan = Chain::Unseen.new.initialize_mode([:branch, :short_circuit] + Chain::Combination::RULES)
    scan.scan(Prism.parse(<<~RUBY).value)
      class Shop
        def quote(amount: 1) = amount
        def run(other) = other.quote(amount: 4)
      end
      #{extra}
    RUBY
    scan.build
    scan.candidates({"p:::Shop#run(other)" => [:typed, type]})[:irregular]
  end

  def test_reference_is_separate_from_shape
    result = classify
    assert_equal({unique_actual: 1}, result[:stages])
    assert_equal({[:reference] => 1}, result[:evidence])
    assert_equal({[:different] => 1}, classify("", "::Other")[:evidence])
  end

  def test_another_compatible_body_removes_uniqueness
    result = classify("class Other; def quote(amount: 2) = nil; end")
    assert_equal({ambiguous: 2}, result[:stages])
    assert_empty result[:evidence]
  end
end
