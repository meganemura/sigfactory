# frozen_string_literal: true

require "minitest/autorun"
require_relative "yield_scope"

class YieldScopeTest < Minitest::Test
  def test_scope_and_precedence
    source = <<~RUBY
      def a(x); return unless block_given?; yield x; end
      def b(xs); xs.each { |x| yield x }; end
      def c; yield; end
      def d; yield 1; yield 2; end
      def e; yield 1, 2; end
      def f; yield *xs; end
      def g; yield 1; end
      def h(x,y); yield x; end
      def i(x); x = nil; yield x; end
      def self.j(x); yield x; end
    RUBY
    assert_equal({direct_candidate: 1, relay_candidate: 1, no_value: 1, multiple_sites: 1,
                  multiple_arguments: 1, expansion_or_keywords: 1, other_expression: 1,
                  other_parameters: 1, other_control_or_binding: 1, singleton: 1}, YieldScope.count(source))
  end

  def test_nested_definition_counted_once
    assert_equal({no_value: 1}, YieldScope.count("def outer; def inner; yield; end; end"))
    assert_equal({}, YieldScope.count("def other; 1; end"))
    assert_nil YieldScope.count("def broken(")
  end
end
