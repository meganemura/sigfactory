# frozen_string_literal: true

require "minitest/autorun"
require_relative "continuations"

class ContinuationsTest < Minitest::Test
  def shop(code)
    counts = Hash.new(0)
    Continuations.new.measure("class Shop\n def price\n#{code}\n end\nend", counts)
    counts
  end

  def test_discard_or_forward
    assert_equal 1, shop("yield\n'paid'")[[:callback, :forward]]
    assert_equal 1, shop("yield")[[:callback, :alternative]]
    assert_equal 1, shop("yield\n'paid' if flag")[[:callback, :alternative]]
  end

  def test_nonlocal
    same = shop("visit { return 'free' if flag }\n'paid'")
    assert_equal 1, same[[:callback, :extra]]
    assert_equal 1, same[:survives_domain]
    assert_equal 1, same[[:exit_replay, false]]
    assert_equal 1, shop("visit { return 0 if flag }\n'paid'")[[:callback, :alternative]]
    assert_equal 1, shop("visit { return if flag }\n'paid'")[[:callback, :alternative]]
    assert_equal 1, shop("visit { return 'free' }\n'paid'\nensure\nreturn 0")[[:callback, :alternative]]
  end

  def test_early_return
    same = shop("return true if flag\ntrue")
    assert_equal 1, same[[:control, :extra]]
    assert_equal 1, same[[:exit_replay, true]]
  end
end
