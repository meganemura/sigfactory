# frozen_string_literal: true

# The contract of a plotted graph's `add_data`: the list of the graph's data
# sets, or nil for a set with no points. README.md beside this file says
# what it stands on.
#
# Boundary: this file writes no signature of its own: the gem ships the
# types. It loads no gem; graph_data_conformance.rb loads SVG::Graph.

require_relative "../../../contract"

module Contracts
  class GraphData < Contract
    about "add_data of a plot or a time series gives the Array of the graph's data sets, or nil where the new set is empty."

    stands_on "svg-graph",
      "lib/SVG/Graph/Graph.rb" => [
        "SVG::Graph::Graph#initialize: @data = []",
        "SVG::Graph::Graph#add_data: @data ||= []",
        "SVG::Graph::Graph#clear_data: @data = []"
      ],
      "lib/SVG/Graph/Plot.rb" => [
        "SVG::Graph::Plot#add_data: @data ||= []",
        "SVG::Graph::Plot#add_data: return if conf[:data].length.zero?",
        "SVG::Graph::Plot#add_data: @data << conf"
      ],
      "lib/SVG/Graph/TimeSeries.rb" => ["SVG::Graph::TimeSeries#add_data: super(data)"]
    at_run_time "@data", guarded: "the gem takes the type away where a file of the app writes the variable"
    observed_by "graph_data_conformance", on: :archives

    TYPE = "::Array[untyped]?"
    WRITERS = ["SVG::Graph::Graph#initialize", "SVG::Graph::Graph#add_data", "SVG::Graph::Graph#clear_data", "SVG::Graph::Plot#add_data"].freeze
    gives "SVG::Graph::Plot#add_data", "(untyped conf) -> #{TYPE}", by: WRITERS, keeps: "@data", core: ["Array#<<"], closed: true
    gives "SVG::Graph::TimeSeries#add_data", "(untyped data) -> #{TYPE}", by: ["SVG::Graph::TimeSeries#add_data", *WRITERS], variables: ["@data"], core: ["Array#<<"], closed: true

    # What each graph gave for a set, a second one, an empty one, and one
    # after clear_data: how many sets the Array holds, or nil.
    SEEN = { "plot" => [1, 2, nil, 1], "series" => [1, 2, nil, 1] }.freeze

    def self.write(page)
      page.observed(**SEEN.transform_keys(&:to_sym))
      nil
    end

    def self.certify(lean, report, _signatures)
      seen = report.fetch("observations")
      rows = %w[plot series].map { |graph| lean.list(seen.fetch(graph).map { _1 ? "some #{Integer(_1)}" : "none" }) }
      lean.decide "agrees", *rows, about: "Each call gave the list that the model gives, or nil."
    end

    def self.examples(probe, _report)
      probe.with(ruby: "", rbs: "class Chart\n  def add_data: (untyped conf) -> #{TYPE}\nend\n")
      probe.accepts "chart.add_data({})&.size", chart: "::Chart", as: "::Integer?"
      probe.refuses "chart.add_data({}).size", chart: "::Chart", as: "::Integer", because: "Ruby::NoMethod"
    end
  end
end
