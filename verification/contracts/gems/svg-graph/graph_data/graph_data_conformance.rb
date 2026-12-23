# frozen_string_literal: true

# Adds sets of points to a plot and a time series on the installed gem.
#
# Boundary: it draws no graph and touches no file.

require_relative "../../../conformance"

Contracts::Conformance.run("graph_data", on: :archives, dependencies_of: %w[svg-graph]) do |check|
  require "SVG/Graph/Plot"
  require "SVG/Graph/TimeSeries"

  size = lambda do |value|
    case value
    when nil then nil
    when Array then value.size
    else raise "add_data gave a #{value.class}"
    end
  end
  rows = lambda do |graph, points|
    given = [points, points, []].map { size.(graph.add_data(data: _1.dup, title: "sales")) }
    graph.clear_data
    given << size.(graph.add_data(data: points.dup, title: "sales"))
  end
  seen = {}
  check.observing do
    seen[:plot] = rows.(SVG::Graph::Plot.new({}), [1, 2, 3, 4])
    seen[:series] = rows.(SVG::Graph::TimeSeries.new({}), [Time.at(0), 2, Time.at(60), 4])
  end
  check.saw(**seen)
end
