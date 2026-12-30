# frozen_string_literal: true

# What the graph_data contract does on a made-up run: it leaves the
# signatures as they are, since the gem declares the types itself; the
# checker holds the uses its examples name; and it stops when no conformance
# ran or the conformance saw another answer.

require "minitest/autorun"
require_relative "../../../contract_case"
require_relative "graph_data"
# The probe measures the uses with the checker of the pipeline.
require_relative "../../../../pipeline/chain"

class GraphDataTest < Minitest::Test
  include Contracts::ContractCase

  BEFORE = "class ::Parcel\nend\n"
  # Made-up evidence, for a run with no lock and no archives.
  SOURCES = { "lib/SVG/Graph/Plot.rb" => { gem: "svg-graph-0.0.0", sha256: "f" * 64 } }.freeze
  SEEN = Contracts::GraphData::SEEN.transform_keys(&:to_sym)

  def test_the_signatures_stay_and_the_checker_holds_the_uses_of_the_examples
    text, report = written("graph_data", text: BEFORE, sources: SOURCES, seen: SEEN)
    assert_equal BEFORE, text
    assert_operator Contracts::GraphData.probe(text, report.merge(written: true)), :>=, 1
  end

  def test_no_conformance_leaves_the_signatures_as_they_are
    assert_equal [BEFORE, { unresolved: "no conformance ran" }], written("graph_data", text: BEFORE)
  end

  def test_another_answer_stops_the_run
    assert_raises(RuntimeError) { written("graph_data", text: BEFORE, sources: SOURCES, seen: SEEN.merge(plot: [1, 2, 2, 1])) }
  end

  # The conformance says how many sets the Array holds, and raises for a
  # value that is neither an Array nor nil.
  def test_the_shipped_types_hold_what_the_conformance_saw
    kinds = ->(sizes) { sizes.map { _1 ? :array : "nil" } }
    assert_shipped_type_holds "graph_data", "SVG::Graph::Plot#add_data", kinds.(SEEN[:plot])
    assert_shipped_type_holds "graph_data", "SVG::Graph::TimeSeries#add_data", kinds.(SEEN[:series])
  end
end
