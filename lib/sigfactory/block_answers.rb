# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require "set"
require_relative "block_types"
require_relative "trees"

module Sigfactory
  # Pure: a Ruby text in, the defs that may give back what their block gives
  # out, as `def with_lock = lock { yield }`. The caller decides what such a
  # method returns, so its type takes that from the caller's block:
  #
  #     def with_lock: [Given] () { () -> Given } -> Given
  #
  # The rule reads where the value of each `yield` goes: out of the def, by
  # itself or through one local that nothing else reads, or nowhere. A def
  # that hands it to other code may change the object, and then the caller's
  # type of it is wrong. Whether what is around the yield passes the value on,
  # as `File.open(path) { yield }` does, is the checker's question: the type
  # it prints for each way out must be the variable, or nil beside it.
  #
  # The checkers read neither `next` nor `break` in a block they solve a type
  # from, so a def that holds one is left out, and so is a name that some
  # call gives a block with one, or a block that the text does not write
  # there (refused). It knows Prism and nothing of Steep or files.
  module BlockAnswers
    # What a decision holds for the result, the method's own type variable.
    TYPE = "Given" #: String

    # The defs of the rule, by the line each opens on and its name.
    # @rbs text: String
    #: (String) -> Array[[Integer, String]]
    def self.scan(text)
      return [] unless text.include?("yield")

      parsed = Trees.parse(text)
      return [] unless parsed.success?

      of(nodes(parsed.value), Prism::DefNode).select { gives?(_1) }.map { [_1.location.start_line, _1.name.to_s] }
    end

    # The names of the methods that a call of the text gives a block whose
    # type may not say what the block gives.
    # @rbs text: String
    #: (String) -> Set[String]
    def self.refused(text)
      of(nodes(Trees.parse(text).value), Prism::CallNode).select do |call|
        case block = call.block
        when Prism::BlockArgumentNode then true
        when Prism::BlockNode then early?(block.body)
        end
      end.to_set { _1.name.to_s }
    end

    # The decision for a def whose ways out the checker printed so, nil for
    # any other.
    # @rbs exits: Array[String]
    #: (Array[String]) -> String?
    def self.type(exits)
      arms = exits.flat_map { Results.arms(_1) }.uniq
      return unless arms.include?(TYPE) && (arms - [TYPE, "nil"]).empty?

      arms.include?("nil") ? "#{TYPE}?" : TYPE
    end

    # A block type with the variable for what the block gives. Where none is
    # handed there is no value, so the method needs one.
    # @rbs block: String
    #: (String) -> String
    def self.block(block) = block.delete_prefix("?").sub(/-> untyped \}\z/, "-> #{TYPE} }")

    # @rbs node: Prism::Node?
    #: (Prism::Node?) -> Array[Prism::Node]
    def self.nodes(node)
      found = [node].compact #: Array[Prism::Node]
      found.each { found.concat(_1.compact_child_nodes) }
      found
    end

    # The nodes of one kind. The checker keeps the wider type after a grep.
    #: (Array[Prism::Node], singleton(Prism::Node)) -> Array[untyped]
    def self.of(found, kind) = found.grep(kind)

    # Whether a `next` or a `break` may end the code early, a loop's own
    # counted too.
    # @rbs body: Prism::Node?
    #: (Prism::Node?) -> bool
    def self.early?(body)
      queue = [body].compact #: Array[Prism::Node]
      while (node = queue.shift)
        return true if node.is_a?(Prism::NextNode) || node.is_a?(Prism::BreakNode)

        queue.concat(node.compact_child_nodes) unless [Prism::BlockNode, Prism::LambdaNode, Prism::DefNode].any? { node.is_a?(_1) }
      end
      false
    end

    # @rbs node: Prism::DefNode
    #: (Prism::DefNode) -> bool
    def self.gives?(node)
      parameters = node.parameters
      return false if parameters&.keyword_rest.is_a?(Prism::ForwardingParameterNode)

      block = parameters&.block
      name = block.is_a?(Prism::BlockParameterNode) ? block.name : nil
      inside = nodes(node.body)
      return false if inside.any? { |each| BlockTypes.hands?(each, name) || BARRED.any? { |kind| each.is_a?(kind) } }
      return false if inside.any? { |each| each.is_a?(Prism::EnsureNode) && nodes(each).any?(Prism::ReturnNode) }

      ends = {} #: Hash[Prism::Node, bool]
      ends.compare_by_identity
      tails(node.body).each { ends[_1] = true }
      of(inside, Prism::ReturnNode).each { |out| tails(out.arguments&.arguments&.then { |values| values.first if values.one? }).each { ends[_1] = true } }
      dropped = of(inside, Prism::StatementsNode).flat_map { _1.body[0...-1] || [] }
      local = written(inside, dropped)
      return false if local && !of(inside, Prism::LocalVariableReadNode).all? { _1.name != local || ends.key?(_1) }

      yields = of(inside, Prism::YieldNode)
      out, rest = yields.partition { ends.key?(_1) }
      rest.reject! { |each| dropped.any? { _1.equal?(each) || (_1.is_a?(Prism::LocalVariableWriteNode) && _1.value.equal?(each)) } }
      rest.empty? && (out.any? || !local.nil?)
    end

    # What leaves a block early, binds a name again unseen, or is a body of
    # its own.
    BARRED = [Prism::NextNode, Prism::BreakNode, Prism::DefNode, Prism::LambdaNode, Prism::ForNode].freeze #: Array[singleton(Prism::Node)]

    # The one local that holds what a yield gave, where only that statement
    # writes it.
    # @rbs inside: Array[Prism::Node]
    # @rbs dropped: Array[Prism::Node]
    #: (Array[Prism::Node], Array[Prism::Node]) -> Symbol?
    def self.written(inside, dropped)
      writes = of(dropped, Prism::LocalVariableWriteNode).select { _1.value.is_a?(Prism::YieldNode) }
      return unless writes.one?

      name = writes.first&.name
      name if inside.one? { |each| each.class.name.to_s.match?(/\APrism::LocalVariable(?:\w*Write|Target)Node\z/) && each.compact_child_nodes && local_name(each) == name }
    end

    # @rbs node: untyped -- one of the nodes that write a local
    #: (untyped) -> Symbol
    def self.local_name(node) = node.name

    # The nodes whose value the code may end with. A call with a block may
    # end with what the block does.
    # @rbs node: Prism::Node?
    #: (Prism::Node?) -> Array[Prism::Node]
    def self.tails(node)
      case node
      when nil then []
      when Prism::StatementsNode then tails(node.body.last)
      when Prism::ParenthesesNode then tails(node.body)
      when Prism::BeginNode
        clause = node.rescue_clause
        rescues = clause ? tails(clause) : [] #: Array[Prism::Node]
        tails(node.else_clause || node.statements) + rescues
      when Prism::RescueNode then tails(node.statements) + tails(node.subsequent)
      when Prism::ElseNode then tails(node.statements)
      when Prism::IfNode then tails(node.statements) + tails(node.subsequent)
      when Prism::UnlessNode then tails(node.statements) + tails(node.else_clause)
      when Prism::RescueModifierNode then tails(node.expression) + tails(node.rescue_expression)
      when Prism::CaseNode then node.conditions.flat_map { tails(_1.statements) } + tails(node.else_clause)
      when Prism::CallNode
        block = node.block
        block.is_a?(Prism::BlockNode) ? tails(block.body) : [node]
      else [node]
      end
    end
  end
end
