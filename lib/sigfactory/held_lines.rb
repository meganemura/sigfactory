# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require "set"

module Sigfactory
  # Where the doubt about a value on one line ends: at the def around it,
  # since the value may go on in a local, or outside every def at all lines
  # of the file that are in none. It is pure: texts in. It knows Prism.
  class HeldLines
    # @rbs @spans: Hash[String, Array[[Integer, Integer]]]
    # @rbs @lengths: Hash[String, Integer]

    # @rbs roots: Hash[String, Prism::Node]
    #: (Hash[String, Prism::Node]) -> void
    def initialize(roots)
      @lengths = roots.transform_values { _1.location.end_line }
      @spans = roots.transform_values do |root|
        nodes = [root] #: Array[Prism::Node]
        nodes.each { nodes.concat(_1.compact_child_nodes) }
        nodes.filter_map { [_1.location.start_line, _1.location.end_line] if _1.is_a?(Prism::DefNode) }
      end
    end

    # Holds the lines around one, and gives the lines on which the defs
    # around it open.
    # @rbs path: String
    # @rbs line: Integer
    # @rbs lines: Set[[String, Integer]]
    #: (String, Integer, Set[[String, Integer]]) -> Array[Integer]
    def hold(path, line, lines)
      spans = @spans.fetch(path, []) #: Array[[Integer, Integer]]
      around = spans.select { |from, to| line.between?(from, to) }
      lines << [path, line]
      around.each { |from, to| (from..to).each { lines << [path, _1] } }
      (1..@lengths.fetch(path, 0)).each { |each| lines << [path, each] unless spans.any? { |from, to| each.between?(from, to) } } if around.empty?
      around.map(&:first)
    end
  end
end
