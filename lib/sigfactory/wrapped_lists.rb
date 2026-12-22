# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require_relative "diagnosis"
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
  # holds the list, since code can change the list there. Any other refusal
  # of a `bot` stays.
  #
  # It is pure: the diagnostics, the calls the checker found, the definitions
  # of the app's texts, and the text of a file in. It knows Prism and nothing
  # of Steep or files.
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
    # The classes and modules where Ruby looks for the methods of a list, of
    # its enumerator, and for `Array()`.
    HOMES = %w[Array Enumerable Enumerator Object Kernel BasicObject].freeze #: Array[String]

    # The nodes that open a scope of locals of its own.
    SCOPES = [Prism::DefNode, Prism::ClassNode, Prism::ModuleNode, Prism::SingletonClassNode, Prism::ProgramNode].freeze #: Array[singleton(Prism::Node)]

    # @rbs @untyped: Hash[String, bool]
    # @rbs @definitions: Array[Redefined::Definition]
    # @rbs @replaced: Hash[Symbol, bool]
    # @rbs @text: ^(String) -> String?
    # @rbs @programs: Hash[String, Prism::Node]

    # Whether the diagnostic may be one of these, by its words alone.
    # @rbs diagnostic: Diagnostic
    #: (Diagnostic) -> bool
    def self.speaks?(diagnostic) = CALLED.match?(diagnostic.message) || TAKEN.match?(diagnostic.message)

    # @rbs calls: Array[Parameters::Call]
    # @rbs definitions: Array[Redefined::Definition]
    # @rbs &text: (String) -> String?
    #: (Array[Parameters::Call], Array[Redefined::Definition]) { (String) -> String? } -> void
    def initialize(calls, definitions, &text)
      # A call has no column, so every `Array()` of a line must agree. An
      # `Array` that the app defines is none.
      @untyped = calls.select { _1.name == WRAPS && _1.receiver.nil? }.group_by { "#{_1.path}:#{_1.line}" }.transform_values do |found|
        found.all? { |call| call.reached == [REACHED] && call.spread.nil? && call.arguments.map(&:last) == ["untyped"] }
      end
      @definitions = definitions.select { |one| one.owners.nil? || one.owners.any? { HOMES.include?(_1.delete_prefix("::")) } }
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
        taker.is_a?(Prism::CallNode) && handed?(diagnostic.path, taker)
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

      takes?(given, node.name) && writes(block.body, node.name).empty? && handed?(path, call)
    end

    # `it` and `_1` belong to the innermost block.
    # @rbs path: String
    # @rbs around: Array[Prism::Node]
    #: (String, Array[Prism::Node]) -> bool
    def implicit?(path, around)
      index = around.rindex { _1.is_a?(Prism::BlockNode) || _1.is_a?(Prism::LambdaNode) } or return false
      call = around[index - 1]
      call.is_a?(Prism::CallNode) && around[index].is_a?(Prism::BlockNode) && handed?(path, call)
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
    def handed?(path, call) = HANDS.include?(call.name) && !replaced?(call.name) && wrapped?(path, call.receiver)

    # Whether the node is an `Array()` of an untyped value, or calls written
    # on it that each give its elements.
    # @rbs path: String
    # @rbs node: Prism::Node?
    #: (String, Prism::Node?) -> bool
    def wrapped?(path, node)
      return false unless node.is_a?(Prism::CallNode) && !replaced?(node.name)
      return KEEPS.include?(node.name) && wrapped?(path, node.receiver) if node.receiver

      node.name == WRAPS.to_sym && @untyped.fetch("#{path}:#{node.location.start_line}", false)
    end

    # Whether the app may give a list's method another body: a definition of
    # the name, or one on a list's own class whose name the text does not say.
    # A name that no text says on an owner that none names either is let be:
    # Rails apps hold such an eval for the attributes of their models.
    # @rbs name: Symbol
    #: (Symbol) -> bool
    def replaced?(name)
      @replaced.fetch(name) do
        @replaced[name] = @definitions.any? { |one| one.names.nil? ? !one.owners.nil? : ClosedWorld.gives?(one, name.to_s) }
      end
    end

    # Each node that gives the local a value, also as a parameter.
    # @rbs node: Prism::Node?
    # @rbs name: Symbol
    #: (Prism::Node?, Symbol) -> Array[Prism::Node]
    def writes(node, name)
      return [] unless node

      found = node.compact_child_nodes.flat_map { writes(_1, name) }
      case node
      when Prism::LocalVariableWriteNode, Prism::LocalVariableTargetNode, Prism::LocalVariableOrWriteNode, Prism::LocalVariableAndWriteNode, Prism::LocalVariableOperatorWriteNode,
           Prism::RequiredParameterNode, Prism::OptionalParameterNode, Prism::RestParameterNode, Prism::RequiredKeywordParameterNode, Prism::OptionalKeywordParameterNode,
           Prism::KeywordRestParameterNode, Prism::BlockParameterNode, Prism::BlockLocalVariableNode
        found.unshift(node) if node.name == name
      end
      found
    end
  end
end
