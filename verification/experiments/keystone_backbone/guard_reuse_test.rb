# frozen_string_literal: true

require "minitest/autorun"
require_relative "guard_reuse"

class GuardReuseTest < Minitest::Test
  def test_identity_and_overwrite
    model = GuardReuse.new(<<~RUBY)
      class Shop
        def first(x)
          x.nil? ? x : nil
        end
        def second(x)
          if x.nil?
            x = unknown
            x
          end
        end
        def third(x)
          x.is_a?(String) ? x : ""
        end
      end
    RUBY
    c = Hash.new(0)
    model.measure(c)
    assert_equal 3, c[:reuse]
    assert_equal 2, c[:screen]
    assert_equal 1, c[:gain]
    assert_equal 1, c[:string_family]
  end
end
