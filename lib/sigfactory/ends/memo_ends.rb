# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require "set"
require_relative "../next_values"
require_relative "../trees"

module Sigfactory
  # Pure: a Ruby text in, the defs whose body ends with a memo of an
  # instance variable (`@x ||= value`) out, each with the variable and the
  # line of the write. It knows Prism and nothing of Steep or files.
  #
  # The checker types such a body from the write alone and leaves the old
  # value out, so Results gives it the type decided for the variable
  # instead. Only a body that is a list of
  # statements counts: a def with rescue or ensure can end with another
  # value, which the checker types on its own.
  #
  # Anywhere else that code reads the value of a `||=` or a `&&=` on a
  # variable, as in `(@x ||= "all").downcase`, there is no place to hand the
  # checker the old value's type, so the def holds no evidence (used).
  module MemoEnds
    # The writes whose value the checker takes from the right side alone. A
    # `||=` on an index or an attribute it reads as `a || (a = b)`.
    WRITES = [Prism::LocalVariableOrWriteNode, Prism::LocalVariableAndWriteNode, Prism::InstanceVariableOrWriteNode, Prism::InstanceVariableAndWriteNode,
              Prism::ClassVariableOrWriteNode, Prism::ClassVariableAndWriteNode, Prism::GlobalVariableOrWriteNode, Prism::GlobalVariableAndWriteNode,
              Prism::ConstantOrWriteNode, Prism::ConstantAndWriteNode, Prism::ConstantPathOrWriteNode, Prism::ConstantPathAndWriteNode].freeze #: Array[singleton(Prism::Node)]

    # The nodes whose own value is the value of their last statement.
    PASSING = [Prism::ParenthesesNode, Prism::BeginNode, Prism::ElseNode, Prism::RescueNode, Prism::EnsureNode].freeze #: Array[singleton(Prism::Node)]

    # @rbs line: Integer -- the line of the def
    # @rbs method: String -- the name of the def
    # @rbs write: Integer -- the line of the `||=`
    # @rbs name: String -- the variable, as `@x`
    Found = Data.define(:line, :method, :write, :name)

    # @rbs text: String
    #: (String) -> Array[Found]
    def self.scan(text)
      found = [] #: Array[Found]
      defs = [] #: Array[[Integer, String]]
      nodes = [Trees.parse(text).value] #: Array[Prism::Node]
      nodes.each do |node|
        nodes.concat(node.compact_child_nodes)
        next unless node.is_a?(Prism::DefNode)

        defs << [node.location.start_line, node.name.to_s]
        memo = last_of(node.body) or next
        found << Found.new(line: node.location.start_line, method: node.name.to_s, write: memo.location.start_line, name: memo.name.to_s)
      end
      # A result names its def by line and name, so two defs that share both
      # name neither.
      counts = defs.tally
      found.reject { counts[[_1.line, _1.method]] != 1 }
    end

    # Each def that reads the value of such a write anywhere but where scan
    # finds it, by its first line with the reason, and the lines that may
    # hold what is made of the value: the def's, or the write's own file
    # outside every def.
    # @rbs text: String
    #: (String) -> NextValues::Found
    def self.used(text)
      return NextValues::NONE unless text.match?(/\|\|=|&&=/)

      tree = Trees.parse(text).value
      places = [] #: Array[[Prism::Node, Array[Prism::DefNode]]]
      read(tree, false, [], places) { |node| WRITES.any? { node.is_a?(_1) } }
      return NextValues::NONE if places.empty?

      defs = {} #: Hash[Integer, String]
      lines = Set.new #: Set[Integer]
      places.each do |write, around|
        line = write.location.start_line
        lines.merge(around.empty? ? 1..tree.location.end_line : around.first.location.start_line..around.first.location.end_line)
        around.each { defs[_1.location.start_line] ||= "it reads the value of `#{write.slice[/\A.*?(?:\|\||&&)=/m]}` at line #{line}, and the checker leaves the variable's old value out" }
      end
      NextValues::Found.new(defs:, lines:)
    end

    # Adds each node the block names whose value something reads, with the
    # defs around it.
    # @rbs node: Prism::Node?
    # @rbs used: bool
    # @rbs around: Array[Prism::DefNode]
    # @rbs places: Array[[Prism::Node, Array[Prism::DefNode]]]
    #: (Prism::Node?, bool, Array[Prism::DefNode], Array[[Prism::Node, Array[Prism::DefNode]]]) { (Prism::Node) -> boolish } -> void
    def self.read(node, used, around, places, &wanted)
      return if node.nil?

      places << [node, around] if used && yield(node)
      children = node.compact_child_nodes
      case node
      when Prism::ProgramNode, Prism::ClassNode, Prism::ModuleNode, Prism::SingletonClassNode
        children.each { read(_1, false, around, places, &wanted) }
      when Prism::StatementsNode
        children.each { read(_1, used && _1.equal?(children.last), around, places, &wanted) }
      when Prism::DefNode
        children.each { read(_1, true, [*around, node], places, &wanted) }
        ending = last_of(node.body)
        places.reject! { |write,| write.equal?(ending) }
      when Prism::IfNode, Prism::UnlessNode
        children.each { read(_1, used || _1.equal?(node.predicate), around, places, &wanted) }
      when Prism::WhileNode, Prism::UntilNode
        children.each { read(_1, _1.equal?(node.predicate), around, places, &wanted) }
      when Prism::CallNode
        # The result of such a method holds nothing of what its block gives.
        dropped = node.block if node.block.is_a?(Prism::BlockNode) && NextValues::IGNORED.include?(node.name)
        children.each { read(_1, true, around, places, &wanted) unless _1.equal?(dropped) }
        dropped&.compact_child_nodes&.each { read(_1, !_1.is_a?(Prism::StatementsNode), around, places, &wanted) }
      else
        passes = PASSING.any? { node.is_a?(_1) }
        children.each { read(_1, passes ? used : true, around, places, &wanted) }
      end
    end

    # The `@x ||= value` a body ends with, through parentheses that hold
    # one statement, or nil.
    # @rbs node: Prism::Node?
    #: (Prism::Node?) -> Prism::InstanceVariableOrWriteNode?
    def self.last_of(node)
      last = node.is_a?(Prism::StatementsNode) ? node.body.last : node
      return last if last.is_a?(Prism::InstanceVariableOrWriteNode)
      return nil unless last.is_a?(Prism::ParenthesesNode)

      inner = last.body
      inner.is_a?(Prism::StatementsNode) && inner.body.size == 1 ? last_of(inner) : nil
    end
  end
end
