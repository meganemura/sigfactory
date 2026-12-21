# frozen_string_literal: true

require "minitest/autorun"
require_relative "format_obligations"

class FormatObligationsTest < Minitest::Test
  def test_independent_dimensions
    counts = YieldScope.count(<<~RUBY, classifier: FormatObligations)
      def a; @x = prepare; respond_to { |f| f.html }; end
      def b; return if skip; respond_to { |f| f.html { "x" } }; end
      def c(x); respond_to { |f| f.xml }; end
      def d; work { nil }; respond_to { |f| f.json { render } }; end
      def e; respond_to { |f| f.html.phone }; end
    RUBY
    assert_equal({"ivar_call/plain/literal": 1, "control/plain/literal": 1,
                  "empty/params/other_selector": 1, "block/plain/other_body": 1,
                  "empty/plain/other": 1}, counts)
  end
end
