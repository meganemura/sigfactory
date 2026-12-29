# frozen_string_literal: true

require "minitest/autorun"
require_relative "context_support"

class ContextSupportTest < Minitest::Test
  include ContextSupport

  def test_both_domains_must_be_full
    pairs = [0, 1].repeated_permutation(2).to_a
    (0..15).to_a.repeated_permutation(2) do |a, b|
      left, right = [a, b].map { |mask| pairs.select.with_index { |_, i| mask[i] == 1 } }
      full = [left, right].all? { |rows| rows.transpose.map(&:uniq).map(&:size) == [2, 2] }
      labels = (left & right).map(&:first).uniq
      expected = full ? 3 : labels.sum { 1 << _1 }
      assert_equal expected, propagate(a, b)
    end
    assert_equal({ empty: 81, forward: 114, alternative: 49, masked: 2,
                   extra: 12, kept: 8, lost: 24 }, measure)
  end
end
