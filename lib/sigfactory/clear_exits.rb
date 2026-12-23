# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require "set"
require_relative "reassigned"

module Sigfactory
  # Pure: a Ruby text, the line of a def, and the locals of it that the
  # checker may keep at a wrong type (Reassigned) in, whether every value
  # the def returns is one the checker typed without them out. Such a def
  # keeps its result.
  #
  # Reading no such local in the exit is not enough. The wrong type goes on
  # to whatever stands beside the local: a block's parameter (`[x].each {
  # |y| return y }`), a list it is put in, a local written on a branch that
  # the checker takes for dead (`y = "a" if x`). So the rule follows no
  # flow and lists no carrier: every local that a statement of the def names
  # together with a held one is held too. It knows Prism and nothing of
  # Steep or files.
  module ClearExits
    # The nodes an exit may stand in where a held local decides whether it
    # runs. Both checkers join the arms of these also where they take one
    # for dead. They leave a dead arm of a `case` out.
    ARMS = [Prism::StatementsNode, Prism::ParenthesesNode, Prism::IfNode, Prism::UnlessNode, Prism::ElseNode, Prism::BeginNode,
            Prism::RescueNode, Prism::EnsureNode, Prism::WhileNode, Prism::UntilNode, Prism::ReturnNode].freeze #: Array[singleton(Prism::Node)]
    # What a test may narrow beside a local.
    NARROWED = [Prism::CallNode, Prism::InstanceVariableReadNode, Prism::ConstantReadNode, Prism::ConstantPathNode].freeze #: Array[singleton(Prism::Node)]

    # A value the def can return, with the nodes around it from the def's
    # own statement inward.
    Exit = Data.define(
      :value, #: Prism::Node
      :around #: Array[Prism::Node]
    )

    # @rbs text: String
    # @rbs line: Integer
    # @rbs names: Array[Symbol]
    #: (String, Integer, Array[Symbol]) -> bool
    def self.clear?(text, line, names)
      return false if names.empty? || names.include?(Reassigned::ANY)

      result = Prism.parse(text)
      return false unless result.success?

      defs = nodes(result.value, into: true).filter_map { |node| node if node.is_a?(Prism::DefNode) && node.location.start_line == line } #: Array[Prism::DefNode]
      body = defs.first&.body
      return false unless body && defs.one?
      return false if nodes(body).any? { |node| node.is_a?(Prism::CallNode) && Reassigned::OPENERS.include?(node.name) }

      statements = parts(body)
      held = joined(statements, names.to_set)
      spelled = narrowed(statements, held)
      last = ending(body)
      statements.all? do |statement|
        exits(statement, last).all? { |each| clean?(each, held, spelled) }
      end
    end

    # Every node under one, itself first, without those of a scope of its
    # own unless into is set.
    # @rbs root: Prism::Node
    # @rbs into: bool
    #: (Prism::Node, ?into: bool) -> Array[Prism::Node]
    def self.nodes(root, into: false)
      found = [root] #: Array[Prism::Node]
      found.each do |node|
        next if !into && !node.equal?(root) && Reassigned::SCOPES.any? { node.is_a?(_1) }

        found.concat(node.compact_child_nodes)
      end
      found
    end

    # The statements of the def's own body, those of its rescue and ensure
    # among them.
    # @rbs body: Prism::Node
    #: (Prism::Node) -> Array[Prism::Node]
    def self.parts(body)
      case body
      when Prism::StatementsNode then body.body
      when Prism::BeginNode, Prism::ElseNode, Prism::EnsureNode then body.compact_child_nodes.flat_map { parts(_1) }
      else [body]
      end
    end

    # The names of the locals a node reads, writes, or binds, a block's
    # parameters and `it` among them.
    # @rbs root: Prism::Node
    #: (Prism::Node) -> Set[Symbol]
    def self.named(root)
      nodes(root).filter_map do |node|
        case node
        when Prism::LocalVariableReadNode, Prism::LocalVariableWriteNode, Prism::LocalVariableOrWriteNode, Prism::LocalVariableAndWriteNode,
             Prism::LocalVariableOperatorWriteNode, Prism::LocalVariableTargetNode,
             Prism::RequiredParameterNode, Prism::OptionalParameterNode, Prism::RestParameterNode, Prism::RequiredKeywordParameterNode,
             Prism::OptionalKeywordParameterNode, Prism::KeywordRestParameterNode, Prism::BlockParameterNode, Prism::BlockLocalVariableNode
          node.name
        when Prism::ItLocalVariableReadNode then :it
        end
      end.to_set
    end

    # @rbs statements: Array[Prism::Node]
    # @rbs held: Set[Symbol]
    #: (Array[Prism::Node], Set[Symbol]) -> Set[Symbol]
    def self.joined(statements, held)
      each = statements.map { named(_1) }
      loop do
        grown = each.select { _1.intersect?(held) }.reduce(held) { |all, names| all | names }
        return held if grown.size == held.size

        held = grown
      end
    end

    # The text of each call, instance variable, and constant that stands in
    # a test beside a held local: the checker may narrow it by that local,
    # as `kind == x` does, from there on.
    # @rbs statements: Array[Prism::Node]
    # @rbs held: Set[Symbol]
    #: (Array[Prism::Node], Set[Symbol]) -> Set[String]
    def self.narrowed(statements, held)
      tests = statements.flat_map { nodes(_1) }.filter_map do |node|
        case node
        when Prism::IfNode, Prism::UnlessNode, Prism::WhileNode, Prism::UntilNode then node.predicate
        end
      end
      tests.select { named(_1).intersect?(held) }.flat_map { nodes(_1) }
           .select { |node| NARROWED.any? { node.is_a?(_1) } }.to_set(&:slice)
    end

    # The statements the def's body can end with.
    # @rbs body: Prism::Node
    #: (Prism::Node) -> Array[Prism::Node]
    def self.ending(body)
      case body
      when Prism::StatementsNode then [body.body.last].compact
      when Prism::ElseNode then body.statements ? ending(body.statements) : []
      when Prism::BeginNode
        # `else` runs after the statements and gives the value in their place.
        [body.else_clause || body.statements, body.rescue_clause].compact.flat_map { ending(_1) }
      else [body]
      end
    end

    # @rbs statement: Prism::Node
    # @rbs last: Array[Prism::Node]
    #: (Prism::Node, Array[Prism::Node]) -> Array[Exit]
    def self.exits(statement, last)
      found = [] #: Array[Exit]
      queue = [[statement, []]] #: Array[[Prism::Node, Array[Prism::Node]]]
      while (node, around = queue.shift)
        next if node.is_a?(Prism::LambdaNode) || Reassigned::SCOPES.any? { node.is_a?(_1) }

        found << Exit.new(value: node, around: around) if node.is_a?(Prism::ReturnNode)
        node.compact_child_nodes.each { queue << [_1, [*around, node]] }
      end
      last.any? { statement.equal?(_1) } ? found + values(statement, []) : found
    end

    # The values a statement can end with. What is no arm is a value as it
    # stands.
    # @rbs node: Prism::Node
    # @rbs around: Array[Prism::Node]
    #: (Prism::Node, Array[Prism::Node]) -> Array[Exit]
    def self.values(node, around)
      within = [*around, node]
      inner =
        case node
        when Prism::StatementsNode then node.body.last(1)
        when Prism::ParenthesesNode then [node.body]
        when Prism::IfNode then [node.statements, node.subsequent]
        when Prism::UnlessNode then [node.statements, node.else_clause]
        when Prism::ElseNode then [node.statements]
        when Prism::BeginNode then [node.else_clause || node.statements, node.rescue_clause]
        when Prism::RescueNode then [node.statements, node.subsequent]
        # A loop gives nil, or what a break in it gives.
        when Prism::WhileNode, Prism::UntilNode then nodes(node).grep(Prism::BreakNode)
        when Prism::ReturnNode then return []
        else return [Exit.new(value: node, around: around)]
        end
      ends = inner.compact #: Array[Prism::Node]
      ends.flat_map { values(_1, within) }
    end

    # @rbs each: Exit
    # @rbs held: Set[Symbol]
    # @rbs spelled: Set[String]
    #: (Exit, Set[Symbol], Set[String]) -> bool
    def self.clean?(each, held, spelled)
      return false if named(each.value).intersect?(held)
      return false if nodes(each.value).any? { |node| NARROWED.any? { node.is_a?(_1) } && spelled.include?(node.slice) }

      each.around.all? { |node| ARMS.any? { node.is_a?(_1) } || !named(node).intersect?(held) }
    end
  end
end
