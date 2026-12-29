# frozen_string_literal: true

require "minitest/autorun"
require_relative "occurrence_cut"

class OccurrenceCutTest < Minitest::Test
  def test_preserves_other_inputs_and_requires_each_stop
    g = Chain::Graph.new
    %w[a b].each { g.add(_1, :write, stop: :outside) }
    g.add("c", :return, source: "a")
    2.times { g.add("c", :return, stop: :expression) }
    options = { "a" => [{}], "b" => [{}],
                "c" => [{ "b" => Set[:receiver] }, { "b" => Set[:nested] }] }
    limited = Chain::OccurrenceCut.relaxation(g, options, [:receiver])
    assert_equal 3, Chain::Minimum.new(limited).forced.size
    full = Chain::Minimum.new(Chain::OccurrenceCut.relaxation(g, options, nil))
    assert_equal 2, full.forced.size
    free = Chain::Minimum.new(Chain::OccurrenceCut.relaxation(g, options, nil, free: true))
    assert_includes free.close(["a"]), "c"
    refute_includes free.close(["b"]), "c"
    refute_includes full.close(["b"]), "c"
    assert_includes full.close(%w[a b]), "c"
  end
end
