# frozen_string_literal: true

require "minitest/autorun"
require_relative "argument_support"

class ArgumentSupportTest < Minitest::Test
  def test_independent_calls
    model = ArgumentSupport.new(<<~RUBY)
      class Shop
        def accept(item)
          nil
        end
        def run
          accept(1)
          accept(unknown)
        end
      end
    RUBY
    counts = Hash.new(0)
    model.audit(counts)
    assert_equal 1, counts[:gains]
    assert_equal 1, counts[:opaque]
    assert_equal 1, counts[[:needed, 1]]
    assert_equal 1, counts[:passes]
  end
end
