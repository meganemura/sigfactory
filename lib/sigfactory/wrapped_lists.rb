# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require_relative "diagnosis"
require_relative "parameters"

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
  # counts: the calls written on it, or on a local that holds it and has no
  # other write, to a parameter of a block that nothing writes. Any other
  # refusal of a `bot` stays.
  #
  # It is pure: the diagnostics, the calls the checker found, and the text of
  # a file in. It knows Prism and nothing of Steep or files.
  class WrappedLists
    # What the checker says of a call on an element, and of a block that
    # takes one.
    CALLED = /\AType `bot` does not have method `([^`]+)`/ #: Regexp
    TAKEN = /\ACannot pass a value of type `::Proc` as a block-pass-argument of type `\^\(bot[,)]/ #: Regexp

    WRAPS = "Array" #: String
    REACHED = "::Kernel#Array" #: String

    # The nodes that open a scope of locals of its own.
    SCOPES = [Prism::DefNode, Prism::ClassNode, Prism::ModuleNode, Prism::SingletonClassNode, Prism::ProgramNode].freeze #: Array[singleton(Prism::Node)]

    # @rbs @untyped: Hash[String, bool]
    # @rbs @text: ^(String) -> String?
    # @rbs @programs: Hash[String, Prism::Node]

    # Whether the diagnostic may be one of these, by its words alone.
    # @rbs diagnostic: Diagnostic
    #: (Diagnostic) -> bool
    def self.speaks?(diagnostic) = CALLED.match?(diagnostic.message) || TAKEN.match?(diagnostic.message)

    # @rbs calls: Array[Parameters::Call]
    # @rbs &text: (String) -> String?
    #: (Array[Parameters::Call]) { (String) -> String? } -> void
    def initialize(calls, &text)
      # A call has no column, so every `Array()` of a line must agree. An
      # `Array` that the app defines is none.
      @untyped = calls.select { _1.name == WRAPS && _1.receiver.nil? }.group_by { "#{_1.path}:#{_1.line}" }.transform_values do |found|
        found.all? { |call| call.reached == [REACHED] && call.spread.nil? && call.arguments.map(&:last) == ["untyped"] }
      end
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
        taker.is_a?(Prism::CallNode) && wrapped?(diagnostic.path, taker.receiver, around)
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

      takes?(given, node.name) && writes(block.body, node.name).empty? && wrapped?(path, call.receiver, around.first(index))
    end

    # `it` and `_1` belong to the innermost block.
    # @rbs path: String
    # @rbs around: Array[Prism::Node]
    #: (String, Array[Prism::Node]) -> bool
    def implicit?(path, around)
      index = around.rindex { _1.is_a?(Prism::BlockNode) || _1.is_a?(Prism::LambdaNode) } or return false
      call = around[index - 1]
      call.is_a?(Prism::CallNode) && around[index].is_a?(Prism::BlockNode) && wrapped?(path, call.receiver, around.first(index))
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

    # Whether the calls written one on the other start at an `Array()` of an
    # untyped value.
    # @rbs path: String
    # @rbs node: Prism::Node?
    # @rbs around: Array[Prism::Node]
    # @rbs local: bool
    #: (String, Prism::Node?, Array[Prism::Node], ?local: bool) -> bool
    def wrapped?(path, node, around, local: true)
      case node
      when Prism::CallNode
        return wrapped?(path, node.receiver, around, local: local) if node.receiver

        node.name == WRAPS.to_sym && @untyped.fetch("#{path}:#{node.location.start_line}", false)
      when Prism::LocalVariableReadNode
        scope = around.rfind { SCOPES.include?(_1.class) }
        return false unless local && scope

        written = writes(scope, node.name)
        only = written.first
        written.size == 1 && only.is_a?(Prism::LocalVariableWriteNode) && wrapped?(path, only.value, around, local: false)
      else false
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
