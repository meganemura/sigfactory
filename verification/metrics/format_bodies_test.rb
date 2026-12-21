# frozen_string_literal: true

require "minitest/autorun"
require_relative "format_bodies"

class FormatBodiesTest < Minitest::Test
  def test_counts_methods_once_and_does_not_claim_dispatch
    counts = YieldScope.count(<<~RUBY, classifier: FormatBodies)
      def a; respond_to { |f| f.html { render }; f.json { render } }; end
      def b; respond_to { |f| f.html; f.json { prepare; render } }; end
      def c; respond_to { |f| f.json { other.render } }; end
      def d; respond_to { |f| f.html { "ok" } }; end
      def e; respond_to { |f| f.xml { render } }; end
      def g; respond_to { |f| f.html { head :ok }; f.json { redirect_to "/" } }; end
    RUBY
    assert_equal({render: 1, "bare+render": 1, other_send: 1, "head+redirect_to": 1}, counts)
  end
end
