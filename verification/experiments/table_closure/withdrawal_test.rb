# frozen_string_literal: true

require "minitest/autorun"
require_relative "withdrawal"

class WithdrawalTest < Minitest::Test
  def test_shift_within_typed_population
    answers = { "m:Shop#list" => [:typed, "::Array[untyped]"], "v:Shop@title" => [:typed, "::String"] }
    after = { "v:Shop@title" => [:typed, "::String"], "m:Shop#list" => [:typed, "::Array[::String]"] }
    rows = Withdrawal.compare(answers, after)
    assert_equal [:partial, :specified, :different_type], rows.first.values_at(:shape, :after, :movement)
    assert_equal :unchanged, rows.last[:movement]
    assert_equal [:removed], Withdrawal.compare(answers, {}).map { _1[:movement] }.uniq
    assert_equal [:introduced], Withdrawal.compare({}, answers).map { _1[:movement] }.uniq
  end

  def test_incomplete_answers
    %i[void interface untyped].each { |status| assert_equal status, Withdrawal.shape([status, nil]) }
    assert_equal :partial, Withdrawal.shape([:typed, "::Object | nil"])
  end
end
