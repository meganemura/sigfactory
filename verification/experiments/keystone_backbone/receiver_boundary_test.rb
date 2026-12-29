# frozen_string_literal: true

require "minitest/autorun"
require_relative "receiver_boundary"

class ReceiverBoundaryTest < Minitest::Test
  def test_same_name_is_only_a_trial
    m = ReceiverBoundary.new(<<~RUBY)
      class Shop
        def amount
          1
        end
        def input
          params.fetch(:x).amount
        end
        def run
          input.round
        end
      end
    RUBY
    c = Hash.new(0)
    m.audit(c)
    assert_equal 1, c[:params]
    assert_equal 1, c[:bounded]
    assert_equal 1, c[:finite_in_group]
    assert_equal 1, c[:combined] - c[:forward]
  end
end
