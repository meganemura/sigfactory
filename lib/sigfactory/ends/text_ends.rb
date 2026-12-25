# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require "set"
require_relative "../closed_world"
require_relative "../trees"

module Sigfactory
  # The defs whose text alone says what they give: every way out ends with a
  # literal, or with a local that only literals write. It is pure: a Ruby text
  # in, the type of each such def by its line out. It knows Prism and nothing
  # of Steep, Rails, or files.
  #
  # A rule that doubts what the checker says of a line, since another method
  # may answer a call there or a list may hold something else, takes the type
  # of the whole def away: the value of the line may go on in a local. A list
  # that the last line writes is an Array whatever the lines above it did, so
  # such a def needs nothing of the checker. What a container holds is
  # untyped here, as the lines above decide that.
  #
  # Code that replaces the def is no matter of this file: the caller asks for
  # it as for any other def.
  module TextEnds
    LITERALS = {
      Prism::StringNode => "::String", Prism::InterpolatedStringNode => "::String", Prism::SymbolNode => "::Symbol", Prism::InterpolatedSymbolNode => "::Symbol",
      Prism::IntegerNode => "::Integer", Prism::FloatNode => "::Float", Prism::RegularExpressionNode => "::Regexp", Prism::InterpolatedRegularExpressionNode => "::Regexp",
      Prism::TrueNode => "bool", Prism::FalseNode => "bool", Prism::NilNode => "nil", Prism::ArrayNode => "::Array[untyped]", Prism::HashNode => "::Hash[untyped, untyped]"
    }.freeze #: Hash[singleton(Prism::Node), String]

    # The calls that run code which may leave the def or write its locals
    # with no word of it in the text.
    UNSEEN = [:binding, *ClosedWorld::STRING_EVALS, *ClosedWorld::METHOD_OBJECTS].to_set.freeze #: Set[Symbol]

    # The calls whose block is a body of its own, which a return may leave
    # and not the def.
    BODIES = %i[lambda define_method define_singleton_method].freeze #: Array[Symbol]

    # What an operator that writes a local again gives, by the type that the
    # local had. An Array's `+` is an Array whatever it is given.
    KEPT = { "::String" => %i[+ * << %], "::Array[untyped]" => %i[+ - | & <<] }.freeze #: Hash[String, Array[Symbol]]

    # The type of each def of the text that its ways out settle, by the line
    # it starts on. Two defs on one line say nothing. defined has the names of
    # the operators that the texts define, which may answer in place of
    # Ruby's own.
    # @rbs text: String
    # @rbs defined: Set[Symbol]
    #: (String, ?Set[Symbol]) -> Hash[Integer, String]
    def self.of(text, defined = Set.new)
      nodes = [Trees.parse(text).value] #: Array[Prism::Node]
      defs = Hash.new { |hash, line| hash[line] = [] } #: Hash[Integer, Array[Prism::DefNode]]
      nodes.each do |node|
        nodes.concat(node.compact_child_nodes)
        defs[node.location.start_line] << node if node.is_a?(Prism::DefNode)
      end
      types = {} #: Hash[Integer, String]
      defs.each do |line, found|
        read = Ends.new(found.fetch(0), defined).found if found.one?
        types[line] = read if read
      end
      types
    end

    # The ways out of one def.
    class Ends
      # @rbs @def: Prism::DefNode
      # @rbs @defined: Set[Symbol]
      # @rbs @nodes: Array[Prism::Node]
      # @rbs @asked: Set[Symbol]

      # @rbs node: Prism::DefNode
      # @rbs defined: Set[Symbol]
      #: (Prism::DefNode, Set[Symbol]) -> void
      def initialize(node, defined)
        @def = node
        @defined = defined
        @nodes = below(node.body) { true }
        @asked = Set.new
      end

      # nil where a way out has a value that the text does not settle, or where
      # each gives nil.
      #: () -> String?
      def found
        return if hidden?

        types = of(@def.body)
        below(@def.body) { !_1.is_a?(Prism::LambdaNode) }.each do |node|
          next unless node.is_a?(Prism::ReturnNode)

          given = node.arguments&.arguments || []
          types += given.size > 1 || given.first.is_a?(Prism::SplatNode) ? ["::Array[untyped]"] : of(given.first)
        end
        types = types.uniq
        return if types.empty? || types.include?(nil) || types == ["nil"]

        # nil goes last, as the checker prints it.
        (types - ["nil"] + (types & ["nil"])).join(" | ")
      end

      private

      # Whether the def runs code that no node of it shows.
      #: () -> bool
      def hidden? = @nodes.any? { _1.is_a?(Prism::CallNode) && (unseen?(_1) || (BODIES.include?(_1.name) && !_1.block.nil?)) }

      # A node and what is below it, but for what is below one that the block
      # passes over. The body of a def is not run here, and its receiver is:
      # `def (count = given).label = 1` writes the local.
      # @rbs node: Prism::Node?
      #: (Prism::Node?) { (Prism::Node) -> boolish } -> Array[Prism::Node]
      def below(node, &)
        nodes = [node].compact
        nodes.each { |each| nodes.concat(each.is_a?(Prism::DefNode) ? [each.receiver].compact : each.compact_child_nodes) if yield(each) }
        nodes
      end

      # Whether a call may run code that no node here shows: by its own name,
      # or by the name it is given.
      #: (Prism::CallNode) -> bool
      def unseen?(node)
        return true if UNSEEN.include?(node.name)
        return false unless ClosedWorld::SENDS.include?(node.name)

        name = node.arguments&.arguments&.first
        return !name.nil? unless name.is_a?(Prism::SymbolNode) || name.is_a?(Prism::StringNode)

        # The names as text: bytes that are no UTF-8 make no Symbol.
        [UNSEEN, ClosedWorld::SENDS].any? { |all| all.any? { _1.name == name.unescaped } }
      end

      # The types of what a node gives: nil among them for a value that the
      # text does not settle, and none where control goes elsewhere.
      #: (Prism::Node?) -> Array[String?]
      def of(node)
        case node
        when nil then ["nil"]
        when Prism::WhileNode, Prism::UntilNode then below(node) { true }.any? { _1.is_a?(Prism::BreakNode) && _1.arguments } ? [nil] : ["nil"]
        when Prism::StatementsNode then of(node.body.last)
        when Prism::ParenthesesNode then of(node.body)
        when Prism::ElseNode then of(node.statements)
        when Prism::IfNode then of(node.statements) + of(node.subsequent)
        when Prism::UnlessNode then of(node.statements) + of(node.else_clause)
        when Prism::CaseNode then node.conditions.flat_map { of(_1) } + of(node.else_clause)
        # A value that no pattern takes raises.
        when Prism::CaseMatchNode then node.conditions.flat_map { of(_1) } + (node.else_clause ? of(node.else_clause) : [])
        when Prism::WhenNode, Prism::InNode then of(node.statements)
        when Prism::BeginNode then body(node)
        when Prism::RescueModifierNode then of(node.expression) + of(node.rescue_expression)
        when Prism::ReturnNode then []
        when Prism::LocalVariableWriteNode, Prism::InstanceVariableWriteNode then of(node.value)
        when Prism::LocalVariableReadNode then local(node)
        when Prism::CallNode then called(node)
        else [LITERALS[node.class]]
        end
      end

      # The body gives nothing where an else runs after it. An ensure gives
      # nothing: a return in it is a way out of its own.
      #: (Prism::BeginNode) -> Array[String?]
      def body(node)
        found = node.else_clause ? of(node.else_clause) : of(node.statements)
        found + (node.rescue_clause ? rescued(node.rescue_clause) : [])
      end

      #: (Prism::RescueNode) -> Array[String?]
      def rescued(node) = of(node.statements) + (node.subsequent ? rescued(node.subsequent) : [])

      # An assignment by a method, as in `card.name = "a"`, gives the value on
      # its right. A call of `raise` settles nothing: any class may have a
      # method of the name.
      #: (Prism::CallNode) -> Array[String?]
      def called(node)
        value = node.arguments&.arguments&.last if node.attribute_write? && !node.safe_navigation?
        value ? of(value) : [nil]
      end

      # A local that a statement of the def's own body writes before the read
      # holds what one of its writes gave, so those must agree.
      #: (Prism::LocalVariableReadNode) -> Array[String?]
      def local(node)
        name = node.name
        return [nil] if !@asked.add?(name) || bound?(name) || !written_before?(node)

        nodes = @nodes #: Array[untyped]
        writes = nodes.select { WRITES.include?(_1.class) && _1.name == name }
        plain, again = writes.partition { !_1.is_a?(Prism::LocalVariableOperatorWriteNode) }
        types = plain.flat_map { of(_1.value) }.uniq
        @asked.delete(name)
        return [nil] unless agree?(types)
        return types if again.empty?
        return [nil] unless types.size == 1

        kept = again.all? { KEPT.fetch(types.first.to_s, []).include?(_1.binary_operator) && !@defined.include?(_1.binary_operator) }
        kept ? types : [nil]
      end

      # Whether what the writes of a local gave says what it holds. Nothing
      # here says which write came last, so they must all give one type.
      #: (Array[String?]) -> bool
      def agree?(types) = types.size == 1

      # Whether anything but a write with a value of its own binds the name:
      # a parameter, one of a block's, a multiple write, a pattern, a rescue.
      #: (Symbol) -> bool
      def bound?(name)
        nodes = @nodes + below(@def.parameters) { true } #: Array[untyped]
        nodes.any? { BINDS.include?(_1.class) && _1.name == name }
      end

      # Whether a statement of the def's own body writes the local before the
      # read. What a rescue reads may come before each of them.
      #: (Prism::LocalVariableReadNode) -> bool
      def written_before?(node)
        body = @def.body
        if body.is_a?(Prism::BeginNode)
          return false if [body.rescue_clause, body.ensure_clause].compact.any? { below(_1) { true }.any?(node) }

          body = body.statements
        end
        return false unless body.is_a?(Prism::StatementsNode)

        body.body.any? { |each| each.location.end_offset <= node.location.start_offset && writes?(each, node.name) }
      end

      # Whether the statement is a write of the name, also through another:
      # `a = b = []`.
      #: (Prism::Node?, Symbol) -> bool
      def writes?(node, name) = node.is_a?(Prism::LocalVariableWriteNode) && (node.name == name || writes?(node.value, name))
    end

    WRITES = [Prism::LocalVariableWriteNode, Prism::LocalVariableOrWriteNode, Prism::LocalVariableAndWriteNode, Prism::LocalVariableOperatorWriteNode].freeze #: Array[singleton(Prism::Node)]
    BINDS = [
      Prism::RequiredParameterNode, Prism::OptionalParameterNode, Prism::RestParameterNode, Prism::BlockParameterNode, Prism::RequiredKeywordParameterNode,
      Prism::OptionalKeywordParameterNode, Prism::KeywordRestParameterNode, Prism::BlockLocalVariableNode, Prism::LocalVariableTargetNode
    ].freeze #: Array[singleton(Prism::Node)]
  end
end
