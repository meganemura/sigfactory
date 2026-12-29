# frozen_string_literal: true

require "minitest/autorun"
require_relative "return_witnesses"

class ReturnWitnessesTest < Minitest::Test
  def test_distinguish_unknown_from_mixed
    m = ReturnWitnesses.new(<<~RUBY)
      class Shop
        def mixed(flag)
          flag ? 1 : "price"
        end
        def optional(flag)
          unknown if flag
        end
        def caller(flag)
          optional(flag)
        end
      end
    RUBY
    c, o = m.paths
    assert_equal %w[::Integer ::String], c.fetch("m:::Shop#mixed")
    refute o["m:::Shop#mixed"]
    %w[optional caller].each do |method|
      id = "m:::Shop##{method}"
      assert_equal ["nil"], c.fetch(id)
      assert o[id]
    end
    counts = Hash.new(0)
    m.audit(counts)
    assert_equal 1, counts[:implicit_nil_fixed]
    assert_equal 1, counts[:mixed_conflict]
  end

  def test_cycle_can_change_the_result
    m = ReturnWitnesses.new(<<~RUBY)
      class Shop
        def price
          flag ? 1 : price
        end
        def looped
          looped
        end
      end
    RUBY
    c, o = m.paths
    assert_equal ["::Integer"], c.fetch("m:::Shop#price")
    assert_empty c.fetch("m:::Shop#looped")
    refute o["m:::Shop#price"]
    counts = Hash.new(0)
    m.audit(counts)
    assert_equal 1, counts[[1, :extra]]
    assert_equal 1, counts[[1, :empty]]
  end
end
