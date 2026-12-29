# frozen_string_literal: true

require "minitest/autorun"
require_relative "block_results"

class BlockResultsTest < Minitest::Test
  def test_normal_block_and_early_escape
    m = BlockResults.new(<<~RUBY)
      class Shop
        def run
          @a = items.map { |x| x }
          @b = items.map(&:price)
          @c = items.map { break 3 }
          @d = items&.map(&:price)
          @e = items.map(&handler)
        end
        def use
          @a.size
          @b.size
          @c.size
          @d.size
          @e.size
        end
      end
    RUBY
    c = Hash.new(0)
    m.audit(c)
    assert_equal 5, c[:sites]
    assert_equal 2, c[:covered]
    assert_equal 1, c[[:inline, :target]]
    assert_equal 2, c[[:both, :target]]
    assert_equal 0, c[[:both, :gain]]
  end
end
