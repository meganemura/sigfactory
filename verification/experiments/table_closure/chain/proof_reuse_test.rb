# frozen_string_literal: true

require "minitest/autorun"
require_relative "proof_reuse"

class ProofReuseTest < Minitest::Test
  def test_frequency_counts_targets_and_preserves_conjunctions
    rows = { a: [Set[:x, :y], Set[:x, :z]], b: [Set[:y]], c: [Set[:y, :w]] }
    assert_equal({ x: 1, y: 2, w: 1 }, Chain::ProofReuse.frequency(rows, mandatory: true))
    assert_equal({ x: 1, y: 3, z: 1, w: 1 }, Chain::ProofReuse.frequency(rows, mandatory: false))
    assert_equal({ b: [Set[:y]] }, Chain::ProofReuse.restrict(rows, Set[:y]))
    assert_equal({ a: [Set[:x, :y]], b: [Set[:y]] }, Chain::ProofReuse.restrict(rows, Set[:x, :y]))
  end
end
