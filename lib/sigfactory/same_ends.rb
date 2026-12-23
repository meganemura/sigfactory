# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require_relative "kept_arguments"
require_relative "tuple_ends"

module Sigfactory
  # Pure: a Ruby text in, the defs that give back what they are handed out:
  # each exit is a read of one and the same parameter, or nil, or a raise.
  # The type of such a method is `[Value] (Value) -> Value`, or `-> Value?`,
  # whatever its callers pass (SIGFACTORY_SAME_RESULTS=1, off by default).
  #
  # Where the body tests the parameter it takes a `Value?`: the checkers take
  # a type parameter for a value that is never nil, and would call the other
  # branch unreachable. A def that raises unless it has a value then takes
  # the nil away, as `(Value?) -> Value`, where the checker accepts its body
  # so. The branch that has no value must then end by the raise or a return in
  # each of its paths: RBS says that `loop` and `sleep` never return, and they
  # do, on a StopIteration and when the thread is woken.
  #
  # The body may do nothing else with the parameter but test it alone.
  # `list << :b` leaves the class of the value and changes what is in it,
  # so a caller's `Array[Integer]` would come back with a symbol, and a
  # `Value` has no methods, so a check refuses `x.name`.
  #
  # Which callers such a type refuses though they run, as `same(*[1])`, is
  # the checker's question (NewLines). It knows Prism and nothing of Steep
  # or files.
  module SameEnds
    # A def of the rule: the line it opens on, its name, the parameter it
    # gives back, whether it may give nil instead, whether one of its exits
    # is a raise, and whether the body tests the parameter.
    Found = Data.define(
      :line, #: Integer
      :name, #: String
      :parameter, #: String
      :nils, #: bool
      :raises, #: bool
      :tested #: bool
    )

    # The code that may run later or somewhere else than where it stands.
    CLOSURES = [Prism::BlockNode, Prism::LambdaNode].freeze #: Array[singleton(Prism::Node)]

    # @rbs text: String
    #: (String) -> Array[Found]
    def self.scan(text)
      return [] unless text.include?("def ")

      parsed = Prism.parse(text)
      return [] unless parsed.success?

      found = [] #: Array[Found]
      queue = [parsed.value] #: Array[Prism::Node]
      while (node = queue.shift)
        queue.concat(node.compact_child_nodes)
        next unless node.is_a?(Prism::DefNode)

        each = of(node)
        found << each if each
      end
      found.sort_by(&:line)
    end

    # @rbs node: Prism::DefNode
    #: (Prism::DefNode) -> Found?
    def self.of(node)
      required = node.parameters ? [*node.parameters.requireds.grep(Prism::RequiredParameterNode), *node.parameters.keywords.grep(Prism::RequiredKeywordParameterNode)] : [] #: Array[Prism::RequiredParameterNode | Prism::RequiredKeywordParameterNode]
      return nil if required.empty? || node.body.nil?

      inside = within(node)
      exits = ends(node.body)
      inside.each { |each| exits += returned(each) if each.is_a?(Prism::ReturnNode) }
      reads = exits.filter_map { |each| each if each.is_a?(Prism::LocalVariableReadNode) }
      name = reads.first&.name
      own = required.find { _1.name == name }
      return nil if own.nil? || exits.include?(:other) || reads.any? { _1.name != name }

      tests = inside.filter_map { |each| each.predicate if each.is_a?(Prism::IfNode) || each.is_a?(Prism::UnlessNode) }
      allowed = reads + tests
      return nil if inside.any? { |each| touches?(each, name.to_s, own, allowed) }
      return nil if !exits.include?(:nil) && inside.any? { |each| passes?(each, name.to_s) }

      Found.new(line: node.location.start_line, name: node.name.to_s, parameter: name.to_s, nils: exits.include?(:nil), raises: raises?(exits, inside), tested: tests.any? { named(_1) == name.to_s })
    end

    # Whether the def leaves by a raise anywhere: what it takes away from the
    # result stands on that call.
    # @rbs exits: Array[Prism::LocalVariableReadNode | Symbol]
    # @rbs inside: Array[Prism::Node]
    #: (Array[Prism::LocalVariableReadNode | Symbol], Array[Prism::Node]) -> bool
    def self.raises?(exits, inside) = exits.include?(:raise) || inside.any? { |each| each.is_a?(Prism::CallNode) && each.receiver.nil? && TupleEnds::RAISES.include?(each.name) }

    # Whether the node tests the parameter and has a branch for no value that
    # may go on after it.
    # @rbs node: Prism::Node
    # @rbs name: String
    #: (Prism::Node, String) -> bool
    def self.passes?(node, name)
      case node
      when Prism::IfNode then branch = node.subsequent
      when Prism::UnlessNode then branch = node.statements
      else return false
      end
      named(node.predicate) == name && !branch.nil? && ends(branch).any? { _1 != :raise }
    end

    # Whether the node may write the parameter, hand it on, or read it for
    # anything but an exit or a test. A name in a closure counts whatever it
    # is, since the closure may run where the text does not show.
    # @rbs node: Prism::Node
    # @rbs name: String
    # @rbs own: Prism::Node
    # @rbs allowed: Array[Prism::Node]
    #: (Prism::Node, String, Prism::Node, Array[Prism::Node]) -> bool
    def self.touches?(node, name, own, allowed)
      return true if node.is_a?(Prism::ForwardingSuperNode)
      return true if CLOSURES.any? { node.is_a?(_1) } && all(node).any? { named(_1) == name || _1.is_a?(Prism::ReturnNode) }
      return node.receiver.nil? && node.name == :binding if node.is_a?(Prism::CallNode)

      named(node) == name && !node.equal?(own) && allowed.none? { _1.equal?(node) }
    end

    # The name a node reads or writes, where it is one of a local's or of a
    # parameter's. A call has a name too, which is no local's.
    # @rbs node: Prism::Node
    #: (Prism::Node) -> String?
    def self.named(node)
      case node
      when Prism::LocalVariableReadNode, Prism::LocalVariableWriteNode, Prism::LocalVariableTargetNode, Prism::LocalVariableOrWriteNode,
           Prism::LocalVariableAndWriteNode, Prism::LocalVariableOperatorWriteNode, Prism::BlockLocalVariableNode, Prism::RequiredParameterNode,
           Prism::OptionalParameterNode, Prism::RequiredKeywordParameterNode, Prism::OptionalKeywordParameterNode, Prism::RestParameterNode,
           Prism::KeywordRestParameterNode, Prism::BlockParameterNode
        node.name.to_s
      end
    end

    # The nodes of the def, without those of a def in it, whose locals are
    # its own.
    # @rbs node: Prism::DefNode
    #: (Prism::DefNode) -> Array[Prism::Node]
    def self.within(node) = [node.parameters, node.body].compact.flat_map { all(_1) }

    # @rbs node: Prism::Node
    #: (Prism::Node) -> Array[Prism::Node]
    def self.all(node)
      found = [] #: Array[Prism::Node]
      queue = [node] #: Array[Prism::Node]
      while (each = queue.shift)
        found << each
        queue.concat(each.compact_child_nodes) unless each.is_a?(Prism::DefNode)
      end
      found
    end

    # What a body ends with: the read of a local, :nil, :raise, or :other.
    # @rbs node: Prism::Node?
    #: (Prism::Node?) -> Array[Prism::LocalVariableReadNode | Symbol]
    def self.ends(node)
      case node
      when nil, Prism::NilNode then [:nil]
      when Prism::LocalVariableReadNode then [node]
      when Prism::StatementsNode then ends(node.body.last)
      when Prism::ParenthesesNode then ends(node.body)
      when Prism::ReturnNode then []
      when Prism::IfNode then ends(node.statements) + ends(node.subsequent)
      when Prism::UnlessNode then ends(node.statements) + ends(node.else_clause)
      when Prism::ElseNode then ends(node.statements)
      when Prism::CaseNode then node.conditions.flat_map { ends(_1.statements) } + ends(node.else_clause)
      when Prism::CallNode then node.receiver.nil? && node.block.nil? && TupleEnds::RAISES.include?(node.name) ? [:raise] : [:other]
      else [:other]
      end
    end

    # @rbs node: Prism::ReturnNode
    #: (Prism::ReturnNode) -> Array[Prism::LocalVariableReadNode | Symbol]
    def self.returned(node)
      values = node.arguments&.arguments || []
      values.size > 1 ? [:other] : ends(values.first)
    end

    # The type a decision holds for the result, and for the parameter.
    # @rbs found: Found
    #: (Found) -> [String, String]
    def self.types(found) = [found.nils, found.tested].map { _1 ? "#{KeptArguments::TYPE}?" : KeptArguments::TYPE }.then { [_1.fetch(0), _1.fetch(1)] }
  end
end
