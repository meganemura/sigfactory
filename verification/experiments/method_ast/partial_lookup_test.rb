# frozen_string_literal: true

require "minitest/autorun"
require_relative "partial_lookup"

class PartialLookupTest < Minitest::Test
  def test_unknown_before_and_after_winner
    result = SourceLookup.read(<<~CODE, "Child", :label)
      module Labels
        def label = 2
      end
      class Parent
        def label = 1
      end
      class Child < Parent
        include Labels
      end
    CODE
    assert_equal %w[Child Labels Parent], result.slots.map(&:owner)
    assert_equal "Labels", PartialLookup.check(result, observed: [0, 1]).owner
    assert_nil PartialLookup.check(result, observed: [1, 2])
    assert_nil PartialLookup.check(result, observed: [0, 2])
  end

  def test_blocked_parent
    result = SourceLookup.read(<<~CODE, "Child", :label)
      class Parent
        def label = 1
      end
      class Child < Parent
        undef_method :label
      end
    CODE
    assert_nil PartialLookup.check(result, observed: [0, 1])
  end
end
