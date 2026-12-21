# frozen_string_literal: true

require "minitest/autorun"
require_relative "super_fallback"

class SuperFallbackTest < Minitest::Test
  def test_instance_methods
    rows = YieldScope.count(<<~RUBY, classifier: SuperFallback)
      def a; @v || super; end
      def b; @v || super(); end
      def c; @v || super(1); end
      def d(x); @v || super; end
      def e; super; end
      def f; super; 1; end
      def self.g; super; end
      def h; @v || super { 1 }; end
      def i; 1; end
    RUBY
    assert_equal({candidate: 2, explicit_arguments: 1, parameters: 1, direct: 1,
                  sequence_or_wrapped: 1, block: 1}, rows)
  end
end
