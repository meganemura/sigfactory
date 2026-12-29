# frozen_string_literal: true

require "minitest/autorun"
require_relative "abrupt_inputs"

class AbruptInputsTest < Minitest::Test
  def match(text)
    Chain::AbruptInputs.candidate?(Prism.parse(text).value.statements.body.first)
  end

  def test_candidate_filter
    assert match("raise ArgumentError")
    assert match("::Kernel.fail")
    refute match("item.raise")
    refute match("::Kernel&.raise")
    refute match("fail { work }")
    refute match("raise rescue 1")
  end
end
