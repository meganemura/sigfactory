# frozen_string_literal: true

require "minitest/autorun"
require_relative "singleton_contexts"

class SingletonContextsTest < Minitest::Test
  def test_only_nonfinal_statements_are_discarded
    parts = Prism.parse("sell; sell").value.statements
    assert_equal %i[discard tail],parts.body.map { |n| Chain::SingletonContexts.context(n,parts) }
  end
end
