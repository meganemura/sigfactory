# frozen_string_literal: true

require "minitest/autorun"
require_relative "predicate_delegates"

class PredicateDelegatesTest < Minitest::Test
  def test_no_effectful_or_nested_delegation
    source = <<~RUBY
      def pure = super
      def fallback = @override || super
      def changed
        @visited = true
        super
      end
      def nested
        def inner = super
      end
      def parameter(x) = super
      def explicit = super()
      def self.singleton = super
      def with_block = super { 1 }
    RUBY
    assert_equal({delegate: 2, fallback: 1, other_body: 1, parameters: 1, block: 1},
                 PredicateDelegates.count([source]))
  end
end
