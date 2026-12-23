# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require_relative "closed_world"
require_relative "diagnosis"
require_relative "outline"
require_relative "parameters"
require_relative "redefined"

module Sigfactory
  # Finds the refusals that speak of the elements of `Array(value)` where
  # value is untyped. The checker takes the first overload that fits, the one
  # that makes `[]` of nil, so the elements have the type `bot`, which no
  # object has, and it refuses every call on them:
  # `Array(params[:ids]).map(&:to_i)`. Such a refusal names no mistake, and a
  # correct name and a misspelled one get the same one. The elements are as
  # untyped as the value.
  #
  # Only the way from `Array(value)` to the element that the text shows
  # counts: calls that are known to give the same elements, written on it one
  # on the other, to a parameter of a block that nothing writes. `fill` and
  # `map` put other values in, whose types the checker knows no better, so a
  # call on one of those may be a mistake, and so may one on a local that
  # holds the list, since code can change the list there. `Array(value)` is
  # the value itself where that is a list, so code that runs between the
  # two may change it by another name: the calls on the way take literals
  # alone and no block, and the block does nothing but call its own
  # parameters. Any other refusal of a `bot` stays.
  #
  # It is pure: the diagnostics, the calls the checker found, the
  # texts of the app's code, and the text of a file in. It knows Prism and
  # nothing of Steep or files.
  class WrappedLists
    # What the checker says of a call on an element, and of a block that
    # takes one.
    CALLED = /\AType `bot` does not have method `([^`]+)`/ #: Regexp
    TAKEN = /\ACannot pass a value of type `::Proc` as a block-pass-argument of type `\^\(bot[,)]/ #: Regexp

    WRAPS = "Array" #: String
    REACHED = "::Kernel#Array" #: String

    # The calls that give the elements they are written on and no other
    # value, as a list or as an enumerator.
    KEEPS = %i[compact drop drop_while each_cons each_entry each_slice filter reject reverse reverse_each rotate select shuffle sort sort_by take take_while to_a uniq].freeze #: Array[Symbol]
    # The calls that hand a block the elements they are written on and no
    # other value of an unknown type: the second one of `each_with_index` is
    # an Integer. `inject` is none, since it hands on what the block gave.
    HANDS = %i[
      all? any? collect collect_concat count cycle detect drop_while each each_cons each_entry each_slice each_with_index filter filter_map find find_all find_index
      flat_map group_by index map max_by min_by none? one? partition reject reverse_each select sort sort_by sum take_while tally_by to_h uniq
    ].freeze #: Array[Symbol]

    # The nodes of a block that only calls its own parameters: each read of a
    # local is asked apart, as is each call (apart?).
    QUIET = [Prism::StatementsNode, Prism::ParenthesesNode, Prism::ArgumentsNode, Prism::AndNode, Prism::OrNode, Prism::IfNode, Prism::ElseNode, Prism::UnlessNode,
             Prism::InterpolatedStringNode, Prism::EmbeddedStatementsNode, Prism::ArrayNode, Prism::HashNode, Prism::KeywordHashNode, Prism::AssocNode,
             Prism::StringNode, Prism::SymbolNode, Prism::IntegerNode, Prism::FloatNode, Prism::NilNode, Prism::TrueNode, Prism::FalseNode, Prism::RegularExpressionNode].freeze #: Array[singleton(Prism::Node)]

    # The nodes that open a scope of locals of its own.
    SCOPES = [Prism::DefNode, Prism::ClassNode, Prism::ModuleNode, Prism::SingletonClassNode, Prism::ProgramNode].freeze #: Array[singleton(Prism::Node)]

    # @rbs @untyped: Hash[String, bool]
    # @rbs @code: Hash[String, String]
    # @rbs @replaced: Hash[Symbol, bool]
    # @rbs @definitions: Array[Redefined::Definition]?
    # @rbs @text: ^(String) -> String?
    # @rbs @programs: Hash[String, Prism::Node]

    # Whether the diagnostic may be one of these, by its words alone.
    # @rbs diagnostic: Diagnostic
    #: (Diagnostic) -> bool
    def self.speaks?(diagnostic) = CALLED.match?(diagnostic.message) || TAKEN.match?(diagnostic.message)

    # @rbs calls: Array[Parameters::Call]
    # @rbs code: Hash[String, String]
    # @rbs &text: (String) -> String?
    #: (Array[Parameters::Call], Hash[String, String]) { (String) -> String? } -> void
    def initialize(calls, code, &text)
      # A call has no column, so every `Array()` of a line must agree. An
      # `Array` that the app defines is none.
      @untyped = calls.select { _1.name == WRAPS && _1.receiver.nil? }.group_by { "#{_1.path}:#{_1.line}" }.transform_values do |found|
        found.all? { |call| call.reached == [REACHED] && call.spread.nil? && call.arguments.map(&:last) == ["untyped"] }
      end
      @code = code
      @replaced = {}
      @text = text
      @programs = {}
    end

    # @rbs diagnostic: Diagnostic
    #: (Diagnostic) -> bool
    def element?(diagnostic)
      return false unless WrappedLists.speaks?(diagnostic)

      program = @programs[diagnostic.path] ||= Prism.parse(@text.call(diagnostic.path) || "").value
      around = around(program, [diagnostic.line, diagnostic.column], CALLED.match(diagnostic.message)&.[](1)&.to_sym) or return false
      node = around.last
      case node
      when Prism::BlockArgumentNode
        taker = around[-2]
        taker.is_a?(Prism::CallNode) && plain?(node) && handed?(diagnostic.path, taker)
      when Prism::CallNode then parameter?(diagnostic.path, node.receiver, around)
      else false
      end
    end

    private

    # The refused node after the nodes around it: a call of the name, or
    # without one the block that a call is handed. The checker points at the
    # name of a call, and at the start of one with `&.`.
    # @rbs node: Prism::Node
    # @rbs at: [Integer, Integer]
    # @rbs name: Symbol?
    # @rbs above: Array[Prism::Node]
    #: (Prism::Node, [Integer, Integer], Symbol?, ?Array[Prism::Node]) -> Array[Prism::Node]?
    def around(node, at, name, above = [])
      above += [node]
      place = node.location if name.nil? && node.is_a?(Prism::BlockArgumentNode)
      place = node.safe_navigation? ? node.location : node.message_loc if name && node.is_a?(Prism::CallNode) && node.name == name
      return above if place && [place.start_line, place.start_character_column] == at

      node.compact_child_nodes.lazy.filter_map { around(_1, at, name, above) }.first
    end

    # Whether the node reads a parameter that a block gets from a wrapped
    # list, and that nothing writes.
    # @rbs path: String
    # @rbs node: Prism::Node?
    # @rbs around: Array[Prism::Node]
    #: (String, Prism::Node?, Array[Prism::Node]) -> bool
    def parameter?(path, node, around)
      return implicit?(path, around) if node.is_a?(Prism::ItLocalVariableReadNode)
      return false unless node.is_a?(Prism::LocalVariableReadNode)
      return implicit?(path, around) if node.name.match?(/\A_[1-9]\z/)

      index = around.rindex { |one| SCOPES.include?(one.class) || (one.is_a?(Prism::BlockNode) && one.locals.include?(node.name)) } or return false
      block = around.fetch(index)
      call = around[index - 1]
      return false unless block.is_a?(Prism::BlockNode) && call.is_a?(Prism::CallNode)

      # A local of the block's own stands in its locals too.
      parameters = block.parameters
      given = parameters.parameters if parameters.is_a?(Prism::BlockParametersNode)
      return false unless given

      takes?(given, node.name) && quiet?(block.body, block.locals) && handed?(path, call)
    end

    # `it` and `_1` belong to the innermost block.
    # @rbs path: String
    # @rbs around: Array[Prism::Node]
    #: (String, Array[Prism::Node]) -> bool
    def implicit?(path, around)
      index = around.rindex { _1.is_a?(Prism::BlockNode) || _1.is_a?(Prism::LambdaNode) } or return false
      call = around[index - 1]
      block = around[index]
      call.is_a?(Prism::CallNode) && block.is_a?(Prism::BlockNode) && quiet?(block.body, block.locals) && handed?(path, call)
    end

    # Whether a parameter that has no default has the name, also one inside
    # parentheses.
    # @rbs node: Prism::Node
    # @rbs name: Symbol
    #: (Prism::Node, Symbol) -> bool
    def takes?(node, name)
      case node
      when Prism::RequiredParameterNode then node.name == name
      when Prism::ParametersNode, Prism::MultiTargetNode then node.compact_child_nodes.any? { takes?(_1, name) }
      else false
      end
    end

    # Whether the call hands its block the elements of an `Array()` of an
    # untyped value.
    # @rbs path: String
    # @rbs call: Prism::CallNode
    #: (String, Prism::CallNode) -> bool
    def handed?(path, call) = HANDS.include?(call.name) && !replaced?(call.name) && quiet?(call.arguments, []) && wrapped?(path, call.receiver)

    # Whether the node is an `Array()` of an untyped value, or calls written
    # on it that each give its elements.
    # @rbs path: String
    # @rbs node: Prism::Node?
    #: (String, Prism::Node?) -> bool
    def wrapped?(path, node)
      return false unless node.is_a?(Prism::CallNode) && !replaced?(node.name)
      if node.receiver
        return KEEPS.include?(node.name) && (node.block.nil? || plain?(node.block)) && quiet?(node.arguments, []) && wrapped?(path, node.receiver)
      end

      node.name == WRAPS.to_sym && @untyped.fetch("#{path}:#{node.location.start_line}", false)
    end

    # Whether the app gives the method another body in sight, on any class: a
    # module with the name may be mixed into a list. A name that the text
    # computes, as `class_eval` of a string does, counts where the same text
    # spells the method's name: the checker refuses a right call on `bot` and
    # a wrong one alike, so a place that only might define the name is no
    # reason to print either.
    # @rbs name: Symbol
    #: (Symbol) -> bool
    def replaced?(name)
      @replaced.fetch(name) do
        @replaced[name] = definitions.any? { |definition| ClosedWorld.gives_in_sight?(definition, name.to_s) { Outline.spelled_names(Prism.parse(@code.fetch(definition.path)).value, [name.to_s]).to_set } }
      end
    end

    # The definitions of the texts that may give a name, without the ones
    # whose module holds only names that another text defines
    # (ClosedWorld.may_replace?).
    #: () -> Array[Redefined::Definition]
    def definitions
      @definitions ||= Redefined.definitions(@code).reject { _1.names.nil? && _1.label.start_with?("prepend", "load of a computed path") }
    end

    # Whether the code does nothing but call the locals named and what their
    # calls give, with literals. It writes no local, leaves no block early,
    # and calls nothing on self, as `binding` is, or on a name from outside,
    # which may be the list that is walked, but for a reader that no list
    # has, as `room.id`.
    # @rbs node: Prism::Node?
    # @rbs locals: Array[Symbol]
    #: (Prism::Node?, Array[Symbol]) -> bool
    def quiet?(node, locals)
      case node
      when nil, Prism::ItLocalVariableReadNode then true
      when Prism::LocalVariableReadNode then locals.include?(node.name) || node.name.match?(/\A_[1-9]\z/)
      when Prism::CallNode then asks?(node) || !node.receiver.nil? && !node.attribute_write? && (node.block.nil? || plain?(node.block)) && [node.receiver, node.arguments].all? { quiet?(_1, locals) }
      else QUIET.include?(node.class) && node.compact_child_nodes.all? { quiet?(_1, locals) }
      end
    end

    # Whether the call only asks a local for something that no list answers:
    # with no argument, no block, and a name that says no change.
    # @rbs node: Prism::CallNode
    #: (Prism::CallNode) -> bool
    def asks?(node)
      node.receiver.is_a?(Prism::LocalVariableReadNode) && node.arguments.nil? && node.block.nil? && node.name.match?(/\A[a-z]\w*\??\z/) && !Array.method_defined?(node.name)
    end

    # Whether the block is a name alone, `&:name`.
    # @rbs block: Prism::Node?
    #: (Prism::Node?) -> bool
    def plain?(block) = block.is_a?(Prism::BlockArgumentNode) && block.expression.is_a?(Prism::SymbolNode)
  end
end
