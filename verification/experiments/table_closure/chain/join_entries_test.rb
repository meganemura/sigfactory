# frozen_string_literal: true

require "minitest/autorun"
require_relative "join_entries"

class JoinEntriesTest < Minitest::Test
  def test_default_uses_prior_argument
    params = Prism.parse("def item(x,y=x); end").value.statements.body.first.parameters
    assert Chain::JoinEntries.preuse?(params,:x)
    refute Chain::JoinEntries.preuse?(params,:y)
  end
end
