# frozen_string_literal: true

require "minitest/autorun"
require_relative "safe_argument"

class SafeArgumentTest < Minitest::Test
  def test_separate_continuations
    source = <<~RUBY
      @x = receiver&.call(arg())
      @y = receiver&.read
      receiver&.write = arg()
      receiver&.each { step }
      receiver&.first&.second
      receiver&.first.to_s
    RUBY
    assert_equal({safe_calls: 7, no_block_or_setter: 5, with_args: 1, direct_call_arg: 1,
                  guarded_next: 1, ordinary_next: 1, ordinary_nil_name: 1, comparisons: 0, field_rhs: 2, field_rhs_args: 1},
                 SafeArgument.count([source]))
  end
end
