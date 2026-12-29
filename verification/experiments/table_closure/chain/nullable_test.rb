# frozen_string_literal: true

require "minitest/autorun"
require_relative "nullable"

class NullableTest < Minitest::Test
  def test_shared_input_and_unused_seed
    g = Chain::Graph.new
    [:a, :b, :c].each { g.add(_1, :write, stop: :unknown) }
    g.add(:one, :pass, source: :a)
    g.add(:two, :pass, source: :one)
    g.add(:two, :pass, source: :b)
    seeds = { a: "::Shop", b: "::Shop", c: "::Shop" }
    results = Chain::Nullable.worlds(g, seeds, g.close(seeds))
    assert_equal 8, results[:worlds]
    assert_equal 3, results[:distinct]
    assert_equal 2, results[:checks]
    assert_equal 0, results[:invariant]
  end
end
