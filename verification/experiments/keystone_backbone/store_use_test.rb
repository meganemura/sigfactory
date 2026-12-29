# frozen_string_literal: true

require "minitest/autorun"
require_relative "store_use"

class StoreUseTest < Minitest::Test
  def test_failure_order_and_argument_barriers
    m = StoreUse.new(<<~RUBY)
      class Shop
        def run
          raise if closed
          @a = input
          @a.price
          @b = input
          @b.price(validate)
          @c = input
          @c&.price
          @d = input || raise
          fail unless done
        end
      end
    RUBY
    a, b, c, d = %w[a b c d].map { |name| m.events.fetch("v:::Shop@" + name).first }
    assert_includes a, :prior
    assert_includes a, :after
    assert_includes a, :reject_array
    assert_includes b, :adjacent
    refute_includes b, :simple
    refute_includes c, :adjacent
    assert_includes d, :inside
  end
end
