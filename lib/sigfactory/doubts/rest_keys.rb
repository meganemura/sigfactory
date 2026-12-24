# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require "set"
require_relative "../next_values"
require_relative "../trees"

module Sigfactory
  # Pure: a Ruby text in, the defs that may give out a key of a `**rest`
  # parameter out, with the lines of the calls and instance variable writes
  # in each. The checkers read each key as a Symbol, and Ruby takes any
  # object there: `row(**{ "x" => 1 })` gives a String, and so does a
  # method that changes the keys of the Hash it is handed. Results leaves
  # such a def untyped, and Workspace leaves untyped a value written to an
  # instance variable or passed to a method on one of those lines. It knows
  # Prism and nothing of Steep, files, or Rails.
  #
  # What gives no key is listed, and every other use of the parameter
  # counts, since a list of what gives one is never whole. The callers are
  # not asked: that each passes symbols settles nothing while the method
  # itself may hand the Hash to code that changes it.
  module RestKeys
    # The reads of a Hash that give a value, a number, or true and false.
    # One with a block or with `&` counts, since the block may take a key.
    READS = %i[[] fetch dig key? has_key? include? member? value? has_value? values values_at fetch_values
               size length count empty? any? none? delete []= store nil? is_a? kind_of? instance_of? !].to_set.freeze #: Set[Symbol]

    # The calls that give a Hash with the same keys, or some of them.
    HASHES = %i[except slice compact merge].to_set.freeze #: Set[Symbol]

    # The nodes whose parameters may take the rest of the keywords.
    TAKERS = [Prism::DefNode, Prism::BlockNode, Prism::LambdaNode].freeze #: Array[singleton(Prism::Node)]

    # @rbs text: String
    #: (String) -> NextValues::Found
    def self.scan(text)
      return NextValues::NONE unless text.include?("**")

      result = Trees.parse(text)
      return NextValues::NONE unless result.success?

      found = {} #: Hash[Integer, [Prism::Node, Symbol, Integer]]
      walk(result.value, result.value, found)
      return NextValues::NONE if found.empty?

      defs = {} #: Hash[Integer, String]
      lines = Set.new #: Set[Integer]
      found.each_value do |scope, name, line|
        if scope.is_a?(Prism::DefNode)
          defs[scope.location.start_line] ||= "`**#{name}` may hold a key that is no Symbol, which the checker takes each key for, and line #{line} may give one out"
        end
        NextValues.carriers(scope, scope, lines)
      end
      NextValues::Found.new(defs: defs, lines: lines)
    end

    # Records each scope that holds such a use, keyed by the scope's
    # identity, with the parameter and the line of the use. A block's own
    # parameter counts for the def around it.
    # @rbs node: Prism::Node
    # @rbs scope: Prism::Node
    # @rbs found: Hash[Integer, [Prism::Node, Symbol, Integer]]
    #: (Prism::Node, Prism::Node, Hash[Integer, [Prism::Node, Symbol, Integer]]) -> void
    def self.walk(node, scope, found)
      if TAKERS.any? { node.is_a?(_1) } && (name = rest_name(node)) && (line = given(node, name))
        found[scope.object_id] ||= [scope, name, line]
      end
      node.compact_child_nodes.each { |child| walk(child, NextValues::SCOPES.any? { child.is_a?(_1) } ? child : scope, found) }
    end

    # The name of a `**rest` parameter that code can read.
    # @rbs node: Prism::Node
    #: (Prism::Node) -> Symbol?
    def self.rest_name(node)
      parameters = case node
                   when Prism::DefNode then node.parameters
                   when Prism::BlockNode, Prism::LambdaNode
                     holder = node.parameters
                     holder.parameters if holder.is_a?(Prism::BlockParametersNode)
                   end
      rest = parameters&.keyword_rest
      rest.name if rest.is_a?(Prism::KeywordRestParameterNode)
    end

    # The line of the first use of the local that may give a key out, nil
    # where none does. A local of the same name that a block declares counts
    # as this one.
    # @rbs node: Prism::Node
    # @rbs name: Symbol
    # @rbs around: Array[Prism::Node]
    #: (Prism::Node, Symbol, ?Array[Prism::Node]) -> Integer?
    def self.given(node, name, around = [])
      return keyless?(node, around, name) ? nil : node.location.start_line if node.is_a?(Prism::LocalVariableReadNode) && node.name == name

      node.compact_child_nodes.each do |child|
        next if NextValues::SCOPES.any? { child.is_a?(_1) }

        line = given(child, name, [node, *around])
        return line if line
      end
      nil
    end

    # Whether the Hash that a node gives goes only where no key comes out:
    # to a listed read, into the keywords of a call, where Project weighs
    # what the call may return, or to the parameter itself.
    # @rbs node: Prism::Node
    # @rbs around: Array[Prism::Node]
    # @rbs name: Symbol
    #: (Prism::Node, Array[Prism::Node], Symbol) -> bool
    def self.keyless?(node, around, name)
      parent, *outer = around
      case parent
      when Prism::CallNode
        return false unless parent.receiver.equal?(node) && parent.block.nil?

        READS.include?(parent.name) || (HASHES.include?(parent.name) && keyless?(parent, outer, name))
      when Prism::IndexOrWriteNode, Prism::IndexAndWriteNode, Prism::IndexOperatorWriteNode then parent.receiver.equal?(node)
      when Prism::AssocSplatNode then outer[0].is_a?(Prism::KeywordHashNode) && outer[1].is_a?(Prism::ArgumentsNode)
      when Prism::LocalVariableWriteNode then parent.name == name
      else false
      end
    end
    private_class_method :walk, :rest_name, :given, :keyless?
  end
end
