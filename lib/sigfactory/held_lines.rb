# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require "set"

module Sigfactory
  # Where the doubt about a value on one line ends. It is pure: texts in. It
  # knows Prism.
  #
  # The value may go on in a local, so the doubt ends at the def around the
  # line. Outside every def it ends at a statement of a body that has no
  # locals of its own, since nothing there carries a value from one statement
  # to the next:
  #
  #     namespace :shop do            # no locals: go in
  #       task(:pack) { pick([x]) }   # held
  #       task(:send) { deliver(1) }  # not held
  #     end
  #
  # Else all lines of the file that are in no def are held.
  class HeldLines
    # @rbs @spans: Hash[String, Array[[Integer, Integer]]]
    # @rbs @roots: Hash[String, Prism::Node]

    # @rbs roots: Hash[String, Prism::Node]
    #: (Hash[String, Prism::Node]) -> void
    def initialize(roots)
      @roots = roots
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
      root = @roots[path]
      statement(root, line).each { |each| lines << [path, each] unless spans.any? { |from, to| each.between?(from, to) } } if around.empty? && root
      around.map(&:first)
    end

    private

    # The lines of the smallest statement around the line that shares no
    # local with another one.
    # @rbs scope: Prism::Node
    # @rbs line: Integer
    #: (Prism::Node, Integer) -> Range[Integer]
    def statement(scope, line)
      whole = scope.location.start_line..scope.location.end_line
      loop do
        found = statements(scope).select { line.between?(_1.location.start_line, _1.location.end_line) }
        each = found.first
        return whole if found.size != 1 || each.nil?

        whole = each.location.start_line..each.location.end_line
        # The value of a block goes to its call alone, and no one reads the
        # value of a call that is a statement.
        inner = each.is_a?(Prism::CallNode) ? each.block : each
        return whole if inner.nil? || !line.between?(inner.location.start_line, inner.location.end_line)

        scope = inner
      end
    end

    # The statements of a body that has no local and takes no parameter.
    # @rbs scope: Prism::Node
    #: (Prism::Node) -> Array[Prism::Node]
    def statements(scope)
      body = case scope
             when Prism::ProgramNode then scope.statements if scope.locals.empty?
             when Prism::BlockNode then scope.body if scope.locals.empty? && scope.parameters.nil?
             when Prism::ClassNode, Prism::ModuleNode, Prism::SingletonClassNode then scope.body if scope.locals.empty?
             end
      body.is_a?(Prism::StatementsNode) ? body.body : []
    end
  end
end
