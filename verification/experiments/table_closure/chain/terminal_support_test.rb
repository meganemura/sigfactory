# frozen_string_literal: true

require "minitest/autorun"
require_relative "terminal_support"

class TerminalSupportTest < Minitest::Test
  def test_join_needs_both_guards
    table = Struct.new(:support).new({"a"=>Set["a","join"],"b"=>Set["b","join"]})
    assert_equal Set["a"], Chain::TerminalSupport.supported(table,Set["a"])
    assert_equal Set["a","b","join"], Chain::TerminalSupport.supported(table,Set["a","b"])
    assert_empty Chain::TerminalSupport.supported(table,Set[])
  end
end
