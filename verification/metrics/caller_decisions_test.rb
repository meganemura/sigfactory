# frozen_string_literal: true

require "minitest/autorun"
require_relative "caller_decisions"

class CallerDecisionsTest < Minitest::Test
  def test_root_only
    source = <<~RUBY
      return if ready?
      return unless obj.ok?
      obj&.ok? ? 1 : 2
      return if first && second
      return if check(1)
      return if list.any? { true }
    RUBY
    assert_equal({conditions: 6, call_roots: 5, no_args_block_or_safe_navigation: 2,
                  implicit_receiver: 1}, CallerDecisions.count([source]))
    assert_raises(RuntimeError) { CallerDecisions.count(["if"]) }
  end
end
