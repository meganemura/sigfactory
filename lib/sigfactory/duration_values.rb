# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require "set"
require_relative "trees"

module Sigfactory
  # Pure: an expression in, the names its value may come from out, for
  # DurationSums, which asks where a length of time such as `5.minutes` may
  # go. A name is that of a method, a variable, or a constant.
  #
  # It follows the value and not the mention: the test of an `if`, a
  # statement in the middle of a body, a comparison, and an interpolation
  # give nothing of theirs. What it does not know gives all that stands in
  # it. It knows Prism and nothing of types or files.
  module DurationValues
    # What stands for a length that is written there, beside the names.
    LENGTH = "" #: String

    UNIT = /\A(?:second|minute|hour|day|week|fortnight|month|year)s?\z/ #: Regexp

    # What Active Support or Ruby gives for a Duration, a number, or a time
    # that is no Duration, whatever it is called on and with. The name counts
    # still, since the app may define a method of the name.
    OTHERS = %i[== != < <= > >= === =~ !~ ! <=> ago from_now since until before after to_i to_f to_s to_sym inspect iso8601
                in_seconds in_minutes in_hours in_days in_weeks in_months in_years class hash object_id size length count].to_set.freeze #: Set[Symbol]

    # What gives the value of its block, and keeps `expires_in: 1.hour` for
    # the store.
    CACHED = %i[fetch fetch_multi].freeze #: Array[Symbol]

    # The values that hold no other.
    PLAIN = [
      Prism::IntegerNode, Prism::FloatNode, Prism::RationalNode, Prism::ImaginaryNode, Prism::StringNode, Prism::InterpolatedStringNode, Prism::XStringNode, Prism::InterpolatedXStringNode,
      Prism::SymbolNode, Prism::InterpolatedSymbolNode, Prism::RegularExpressionNode, Prism::InterpolatedRegularExpressionNode, Prism::NilNode, Prism::TrueNode, Prism::FalseNode,
      Prism::SelfNode, Prism::DefNode, Prism::DefinedNode, Prism::MatchPredicateNode, Prism::SourceFileNode, Prism::SourceLineNode
    ].freeze #: Array[singleton(Prism::Node)]

    # What leaves a body with a value.
    EXITS = [Prism::ReturnNode, Prism::NextNode, Prism::BreakNode].freeze #: Array[singleton(Prism::Node)]

    # Each node of a text with the scope of its locals: the def it stands in,
    # which counts as in its own. Blocks share the scope around them.
    # @rbs text: String
    # @rbs file: String -- what tells the text from another
    #: (String, String) -> Array[[Prism::Node, String]]
    def self.scoped(text, file)
      nodes = [[Trees.parse(text).value, file]] #: Array[[Prism::Node, String]]
      nodes.each do |node, scope|
        node.compact_child_nodes.each { |child| nodes << [child, child.is_a?(Prism::DefNode) ? "#{file}:#{child.location.start_offset}" : scope] }
      end
    end

    # A local by its name in its scope. The space keeps it from every other
    # name.
    # @rbs name: Symbol | String
    # @rbs scope: String
    #: (Symbol | String, String) -> String
    def self.local(name, scope) = "#{scope} #{name}"

    # The names that the value of a node may come from.
    # @rbs node: Prism::Node?
    # @rbs scope: String
    #: (Prism::Node?, String) -> Array[String]
    def self.of(node, scope)
      return [] if node.nil? || PLAIN.include?(node.class)

      case node
      when Prism::StatementsNode then of(node.body.last, scope)
      when Prism::ParenthesesNode then of(node.body, scope)
      when Prism::BeginNode then [node.statements, node.rescue_clause, node.else_clause].flat_map { of(_1, scope) }
      when Prism::RescueNode, Prism::IfNode then of(node.statements, scope) + of(node.subsequent, scope)
      when Prism::RescueModifierNode then of(node.expression, scope) + of(node.rescue_expression, scope)
      when Prism::UnlessNode then of(node.statements, scope) + of(node.else_clause, scope)
      when Prism::CaseNode, Prism::CaseMatchNode then [*node.conditions, node.else_clause].flat_map { of(_1, scope) }
      when Prism::WhenNode, Prism::InNode, Prism::ElseNode then of(node.statements, scope)
      # The left side of `&&` is the value only where it is nil or false.
      when Prism::AndNode then of(node.right, scope)
      when Prism::CallNode then called(node, scope)
      when Prism::BlockNode, Prism::LambdaNode then body(node.body, scope)
      when Prism::BlockArgumentNode then node.expression.is_a?(Prism::SymbolNode) ? named(node.expression.unescaped) : of(node.expression, scope)
      when Prism::LocalVariableReadNode then [local(node.name, scope)]
      when Prism::ItLocalVariableReadNode then [local("it", scope)]
      when Prism::InstanceVariableReadNode, Prism::ClassVariableReadNode, Prism::GlobalVariableReadNode, Prism::ConstantReadNode, Prism::ConstantPathNode
        node.name == :Duration ? [LENGTH] : [node.name.to_s]
      else node.compact_child_nodes.flat_map { of(_1, scope) }
      end
    end

    # The names that the body of a method or a block may give.
    # @rbs node: Prism::Node?
    # @rbs scope: String
    #: (Prism::Node?, String) -> Array[String]
    def self.body(node, scope)
      return [] unless node

      nodes = [node] #: Array[Prism::Node]
      nodes.each { nodes.concat(_1.compact_child_nodes) unless _1.is_a?(Prism::DefNode) }
      of(node, scope) + nodes.flat_map { |part| EXITS.include?(part.class) ? part.compact_child_nodes.flat_map { of(_1, scope) } : [] }
    end

    # Each name that a node gives a value, with the names that the value may
    # come from: a variable, a constant, a method, and the parameters of a
    # block, which take what the call it stands on is handed.
    # @rbs node: Prism::Node
    # @rbs scope: String
    #: (Prism::Node, String) -> Array[[String, Array[String]]]
    def self.given(node, scope)
      case node
      when Prism::DefNode then [[node.name.to_s, body(node.body, scope)]]
      when Prism::MultiWriteNode then locals(node, scope).map { [_1, of(node.value, scope)] }
      when Prism::ForNode then locals(node.index, scope).map { [_1, of(node.collection, scope)] }
      when Prism::CallNode
        block = node.block
        return [] unless block.is_a?(Prism::BlockNode) && (taken = block.parameters)

        handed = of(node.receiver, scope) + (node.arguments&.arguments || []).flat_map { of(_1, scope) }
        handed.empty? ? [] : parameters(taken, scope).map { [_1, handed] }
      when Prism::ConstantPathWriteNode then [[node.target.name.to_s, of(node.value, scope)]]
      when Prism::CallOrWriteNode, Prism::CallAndWriteNode, Prism::CallOperatorWriteNode then []
      else
        written = node #: untyped
        return [] unless written.respond_to?(:name) && written.respond_to?(:value)

        [[node.class.name.to_s.match?(/LocalVariable|Parameter/) ? local(written.name, scope) : written.name.to_s, of(written.value, scope)]]
      end
    end

    # The names of the parameters of a def or a block.
    # @rbs node: Prism::Node
    # @rbs scope: String
    #: (Prism::Node, String) -> Array[String]
    def self.parameters(node, scope)
      case node
      when Prism::NumberedParametersNode then (1..node.maximum).map { local("_#{_1}", scope) }
      when Prism::ItParametersNode then [local("it", scope)]
      else
        nodes = [node] #: Array[untyped]
        nodes.each { nodes.concat(_1.compact_child_nodes) }
        nodes.filter_map { local(_1.name, scope) if _1.class.name.to_s.include?("Parameter") && _1.respond_to?(:name) && _1.name }
      end
    end

    # @rbs node: Prism::CallNode
    # @rbs scope: String
    #: (Prism::CallNode, String) -> Array[String]
    def self.called(node, scope)
      receiver = node.receiver
      given = node.arguments&.arguments || [] #: Array[Prism::Node]
      made = node.name == :new && (receiver.is_a?(Prism::ConstantReadNode) || receiver.is_a?(Prism::ConstantPathNode))
      name = named(node.name.to_s, bare: receiver && given.empty?).reject { made } # `Crate.new` gives a Crate
      return name if OTHERS.include?(node.name) || node.name.end_with?("?")

      block = node.block
      # `list[key]` gives what the list holds, not the key.
      given = given.reject { node.name == :[] || (block && CACHED.include?(node.name) && _1.is_a?(Prism::KeywordHashNode)) } if receiver
      name + [receiver, *given, block].flat_map { of(_1, scope) }
    end
    private_class_method :called

    # @rbs name: String
    # @rbs bare: untyped -- whether it is called on a value and handed none
    #: (String, ?bare: untyped) -> Array[String]
    def self.named(name, bare: true) = bare && UNIT.match?(name) ? [LENGTH] : [name]
    private_class_method :named

    # The locals and the other variables among the targets of a node.
    # @rbs node: Prism::Node
    # @rbs scope: String
    #: (Prism::Node, String) -> Array[String]
    def self.locals(node, scope)
      case node
      when Prism::MultiWriteNode, Prism::MultiTargetNode then [*node.lefts, node.rest, *node.rights].compact.flat_map { locals(_1, scope) }
      when Prism::SplatNode then node.expression ? locals(node.expression, scope) : []
      when Prism::LocalVariableTargetNode then [local(node.name, scope)]
      when Prism::InstanceVariableTargetNode, Prism::ClassVariableTargetNode, Prism::GlobalVariableTargetNode, Prism::ConstantTargetNode then [node.name.to_s]
      else []
      end
    end
    private_class_method :locals
  end
end
