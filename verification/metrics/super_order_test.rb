# frozen_string_literal: true

require "minitest/autorun"
require_relative "super_order"

class SuperOrderTest < Minitest::Test
  def test_order
    rows = YieldScope.count(<<~RUBY, classifier: SuperOrder)
      def initialize(x); super; @x = x; end
      def a; @x = "x"; super; end
      def b; @x = call; super; end
      def c; log; super; log; end
      def d; log; super if ok; end
      def e; super; super; end
      def f; super; end
    RUBY
    assert_equal({after_init_ivar_local: 1, before_method_ivar_string: 1,
                  before_method_ivar_with_call: 1, both: 1, nested: 1, multiple: 1}, rows)
  end
end
