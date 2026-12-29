# frozen_string_literal: true

require "minitest/autorun"
require_relative "result_guards"

class ResultGuardsTest < Minitest::Test
  def eligible(body)
    Chain::ResultGuards.single_exit?(Prism.parse("def run; #{body}; end").value.statements.body.first)
  end

  def test_explicit_return_bypasses_a_tail_check
    assert eligible("if ok; 1; else; result; end")
    refute eligible("return 1 if ok; result")
    refute eligible("items.each { return 1 }; result")
    refute eligible("work; rescue; fallback")
  end
end
