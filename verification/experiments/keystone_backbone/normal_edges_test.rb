# frozen_string_literal: true

require "minitest/autorun"
require_relative "normal_edges"

class NormalEdgesTest < Minitest::Test
  def test_abrupt_and_short_circuit
    model = NormalEdges.new(<<~RUBY)
      class Shop
        def price
          ready ? 1 : raise
        end
        def stop
          fail
        end
        def other
          ready ? 1 : service.raise
        end
        def fallback
          nil || "price"
        end
        def skip
          false && unknown
        end
      end
    RUBY
    c = Hash.new(0)
    model.audit(c)
    assert_equal 1, c[[:exit, :gain]]
    assert_equal 1, c[[:exit, 1, 0]]
    assert_equal 2, c[[:short, :gain]]
    assert_equal 3, c[[:both, :gain]]
  end
end
