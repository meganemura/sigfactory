# frozen_string_literal: true

require "minitest/autorun"
require_relative "format_scope"

class FormatScopeTest < Minitest::Test
  def test_terminal_calls_only
    counts = YieldScope.count(<<~RUBY, classifier: FormatScope)
      def a; respond_to { |f| f.html { "yes" } }; end
      def b; work; respond_to { |f| f.html }; end
      def c(x); respond_to { |f| f.html }; end
      def d; respond_to { |f| f.instance_exec { html } }; end
      def e; respond_to { |f| f.html }; other; end
      def self.f; respond_to { |f| f.html }; end
      def g; other.respond_to { |f| f.html }; end
    RUBY
    assert_equal({candidate: 1, preceding_statements: 1, parameters: 1, unsupported_registration_or_result: 1}, counts)
  end
end
