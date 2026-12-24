# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require "set"
require_relative "../next_values"
require_relative "../specs"

module Sigfactory
  # The calls whose value goes nowhere but into their own statement, and
  # whose statement gives its value to no one, as `sign_in "kay"` in a test
  # and `require "json"` at the top of a file. Where such a call runs another
  # body than the checker reads, no type but those on the lines of the
  # statement stands on it. Pure: one text in, the lines of the statement by
  # the call out. It knows Prism and nothing of the checkers or of files.
  #
  # A statement counts only where it is made of the listed nodes: one that
  # writes a variable, takes a block, or chooses between two values may tell
  # the checker something of the lines after it.
  class ConfinedCalls
    # What carries a value on inside a statement, and what holds none.
    NODES = [
      Prism::CallNode, Prism::ArgumentsNode, Prism::ParenthesesNode, Prism::ArrayNode, Prism::HashNode, Prism::KeywordHashNode,
      Prism::AssocNode, Prism::RangeNode, Prism::InterpolatedStringNode, Prism::InterpolatedSymbolNode, Prism::EmbeddedStatementsNode,
      Prism::StringNode, Prism::SymbolNode, Prism::RegularExpressionNode, Prism::IntegerNode, Prism::FloatNode, Prism::NilNode,
      Prism::TrueNode, Prism::FalseNode, Prism::SelfNode, Prism::ConstantReadNode, Prism::ConstantPathNode, Prism::LocalVariableReadNode,
      Prism::InstanceVariableReadNode, Prism::SourceFileNode, Prism::SourceLineNode
    ].to_set.freeze #: Set[Class]

    # The calls of a test whose block gives its value to no one. `let` and
    # its kin give it to the method they define.
    TESTS = (%w[test setup teardown] + Specs::GROUPS + Specs::INSTANCE_BLOCKS.keys - %w[let let! given given! subject subject!]).to_set(&:to_sym).freeze #: Set[Symbol]

    # A statement: its first and its last line, and the calls in it, each by
    # the lines that a checker may name it by and its name.
    Statement = Data.define(
      :from, #: Integer
      :to, #: Integer
      :calls #: Array[[Array[Integer], String]]
    )

    # @rbs @found: Hash[[Integer, String], Array[Statement]]
    # @rbs @others: Set[[Integer, String]]
    # @rbs @stops: Set[Symbol]

    # stops holds the names that some signature says never return. After a
    # call of one the checker reads nothing.
    # @rbs tree: Prism::Node
    # @rbs stops: Set[Symbol]
    #: (Prism::Node, Set[Symbol]) -> void
    def initialize(tree, stops)
      @found = {}
      @others = Set.new
      @stops = stops
      read(tree, true)
    end

    # The statements that hold a call of the name on the line, or nil where one
    # of those calls may say something of the lines around it.
    # @rbs line: Integer
    # @rbs name: String
    #: (Integer, String) -> Array[Statement]?
    def statements(line, name) = @others.include?([line, name]) ? nil : @found[[line, name]]

    private

    # dropped says that nothing reads the value of the node.
    # @rbs node: Prism::Node
    # @rbs dropped: bool
    #: (Prism::Node, bool) -> void
    def read(node, dropped)
      if dropped && node.is_a?(Prism::CallNode) && confined?(node)
        note(node)
        return
      end

      case node
      when Prism::StatementsNode
        node.body.each { read(_1, dropped || !_1.equal?(node.body.last)) }
      when Prism::ProgramNode then read(node.statements, true)
      when Prism::ClassNode, Prism::ModuleNode, Prism::SingletonClassNode
        node.compact_child_nodes.each { read(_1, dropped && _1.equal?(node.body)) }
      when Prism::IfNode, Prism::UnlessNode
        node.compact_child_nodes.each { read(_1, dropped && !_1.equal?(node.predicate)) }
      when Prism::ElseNode, Prism::ParenthesesNode, Prism::BlockNode
        node.compact_child_nodes.each { read(_1, dropped) }
      when Prism::CallNode
        lines(node).each { @others << [_1, node.name.to_s] }
        ignored = dropped && (NextValues::IGNORED.include?(node.name) || TESTS.include?(node.name))
        node.compact_child_nodes.each { read(_1, ignored && _1.is_a?(Prism::BlockNode)) }
      else
        node.compact_child_nodes.each { read(_1, false) }
      end
    end

    # @rbs node: Prism::Node
    #: (Prism::Node) -> bool
    def confined?(node)
      nodes = [node] #: Array[Prism::Node]
      nodes.all? do |each|
        nodes.concat(each.compact_child_nodes)
        next plain?(each.expression) if each.is_a?(Prism::BlockArgumentNode)
        next each.body.size == 1 if each.is_a?(Prism::StatementsNode)

        NODES.include?(each.class) && !(each.is_a?(Prism::CallNode) && @stops.include?(each.name))
      end
    end

    # @rbs node: Prism::Node?
    #: (Prism::Node?) -> bool
    def plain?(node) = node.is_a?(Prism::SymbolNode)

    # @rbs node: Prism::Node
    #: (Prism::Node) -> void
    def note(node)
      nodes = [node] #: Array[Prism::Node]
      nodes.each { |each| nodes.concat(each.compact_child_nodes) }
      calls = nodes.filter_map { |each| [lines(each), each.name.to_s] if each.is_a?(Prism::CallNode) } #: Array[[Array[Integer], String]]
      statement = Statement.new(from: node.location.start_line, to: node.location.end_line, calls:)
      calls.each { |lines, name| lines.each { |line| (@found[[line, name]] ||= []) << statement } }
    end

    # A checker names a call by the line it starts on or by the one its name
    # stands on.
    # @rbs call: Prism::CallNode
    #: (Prism::CallNode) -> Array[Integer]
    def lines(call) = [call.location.start_line, call.message_loc&.start_line].compact.uniq
  end
end
