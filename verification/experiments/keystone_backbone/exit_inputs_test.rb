# frozen_string_literal: true

require "minitest/autorun"
require_relative "exit_inputs"

class ExitInputsTest < Minitest::Test
  def measure(jump, tail)
    source = <<~SHOP
      class Shop
        def paid = true
        def available
          items.each { |item| return #{jump} if item }
          #{tail}
        end
      end
    SHOP
    counts = Hash.new(0)
    ExitInputs.new.measure(source, counts)
    counts
  end

  def test_two_values_one_type
    result = measure("true", "false")
    assert_equal 1, result[[:result, :alternative]]
    assert_equal 1, result[[:type, :extra]]
    assert_equal 1, result[[:reason, :hidden_return]]
    assert_equal 12, result[:models]
    assert_equal 1, result[:uncovered_exit]
    assert_equal 1, result[:joined]
  end

  def test_nonliteral_and_controls
    result = measure("paid", "false")
    assert_equal 1, result[[:explicit, :resolved_nonliteral]]
    assert_equal 1, result[[:type, :extra]]
    assert_equal 1, measure("0", "false")[[:type, :alternative]]
    assert_equal 1, measure("nil", "false")[[:type, :alternative]]
    assert_equal 1, measure("unknown", "true")[[:type, :alternative]]
    assert_equal 1, measure("true", "false if flag")[[:type, :alternative]]
  end
end
