# frozen_string_literal: true

require "minitest/autorun"
require_relative "dispatch_boundary"

class DispatchBoundaryTest < Minitest::Test
  def test_all_targets_must_be_bounded
    source = <<~RUBY
      class Shop
        def set
          @source = flag ? First.new : Second.new
        end
        def result
          @source.price
        end
        def use
          result.round
        end
      end
      class First
        def price
          1
        end
      end
      class Second
        def price
          nil
        end
      end
    RUBY
    c = Hash.new(0)
    DispatchBoundary.new(source).audit(c)
    assert_equal 1, c[[:base, :choice]]
    assert_equal 1, c[[:base, :multi]]
    assert_equal 1, c[[:base, :gain]]
    open = Hash.new(0)
    DispatchBoundary.new(source.sub("nil", "unknown")).audit(open)
    assert_equal 0, open[[:base, :new]]
  end
end
