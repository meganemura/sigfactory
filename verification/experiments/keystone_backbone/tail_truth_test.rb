# frozen_string_literal: true

require "minitest/autorun"
require_relative "tail_truth"

class TailTruthTest < Minitest::Test
  def test_decisions_are_forward
    m = TailTruth.new(<<~RUBY)
      class Shop
        def known
          false
        end
        def first
          known ? unknown : 1
        end
        def second
          1 unless true
        end
        def third
          unknown ? 1 : 2.0
        end
        def fourth
          (unknown && false) ? unknown : 1
        end
      end
    RUBY
    c = Hash.new(0)
    m.audit(c)
    assert_equal 4, c[:eligible]
    assert_equal 3, c[:forward_gain]
    assert_equal 2, c[[1, 1]]
  end
end
