# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require_relative "trees"

module Sigfactory
  # The types of the arguments that a text writes as a literal. A rule that
  # doubts what the checker says of a line, since a local there may hold
  # another value by then, says nothing against `new(max_idle: 1)`: the
  # argument is what the text spells.
  #
  # It is pure: a text in, and for each line and method name the types of the
  # literals that every call of the name on that line passes, out. A call
  # keeps its place only where no splat stands in front of it.
  module LiteralArguments
    NONE = [Hash.new.freeze, Hash.new.freeze].freeze #: [Hash[Integer, String], Hash[String, String]]

    # @rbs text: String
    #: (String) -> Hash[[Integer, String], [Hash[Integer, String], Hash[String, String]]]
    def self.of(text)
      found = {} #: Hash[[Integer, String], Array[[Hash[Integer, String], Hash[String, String]]]]
      pending = [Trees.parse(text).value] #: Array[Prism::Node]
      while (node = pending.pop)
        (found[[node.location.start_line, node.name.to_s]] ||= []) << passed(node) if node.is_a?(Prism::CallNode)
        pending.concat(node.compact_child_nodes)
      end
      found.transform_values do |rows|
        rows.reduce { |(places, keys), (others, other_keys)| [places.select { |at, type| others[at] == type }, keys.select { |key, type| other_keys[key] == type }] } || NONE
      end
    end

    # @rbs node: Prism::CallNode
    #: (Prism::CallNode) -> [Hash[Integer, String], Hash[String, String]]
    def self.passed(node)
      list = node.arguments&.arguments || [] #: Array[Prism::Node]
      places = {} #: Hash[Integer, String]
      list.take_while { !_1.is_a?(Prism::SplatNode) }.each_with_index { |argument, at| (type = type(argument)) && places[at] = type }
      keys = {} #: Hash[String, String]
      last = list.last
      if last.is_a?(Prism::KeywordHashNode) && last.elements.all?(Prism::AssocNode) && !computed_key?(last)
        last.elements.each do |pair|
          next unless pair.is_a?(Prism::AssocNode) && (key = pair.key).is_a?(Prism::SymbolNode) && (name = key.unescaped)

          # The last value under a key wins.
          type = type(pair.value)
          type ? keys[name] = type : keys.delete(name)
        end
      end
      [places, keys]
    end

    # The calls, by line and name, that write a key the text does not show
    # beside others: in `stow(label: 1, key => :s)` the key may be label too,
    # and its value then takes the place of the 1. The checkers type the call
    # by the keys that are spelled.
    # @rbs text: String
    #: (String) -> Set[[Integer, String]]
    def self.with_computed_keys(text)
      found = Set.new #: Set[[Integer, String]]
      return found unless text.match?(/=>|#\{/)

      nodes = [Trees.parse(text).value] #: Array[Prism::Node]
      nodes.each do |node|
        nodes.concat(node.compact_child_nodes)
        last = node.arguments&.arguments&.last if node.is_a?(Prism::CallNode)
        found << [node.location.start_line, node.name.to_s] if node.is_a?(Prism::CallNode) && last.is_a?(Prism::KeywordHashNode) && computed_key?(last)
      end
      found
    end

    # @rbs hash: Prism::KeywordHashNode
    #: (Prism::KeywordHashNode) -> bool
    def self.computed_key?(hash)
      hash.elements.any? { |pair| pair.is_a?(Prism::AssocNode) && KEYS.none? { _1 === pair.key } }
    end

    # The keys that a text shows not to be another keyword.
    KEYS = [Prism::SymbolNode, Prism::StringNode, Prism::IntegerNode].freeze #: Array[singleton(Prism::Node)]

    # The call with no type for what it passes by a key.
    # @rbs call: Parameters::Call
    #: (Parameters::Call) -> Parameters::Call
    def self.keyless(call) = call.with(keywords: call.keywords.transform_values { "untyped" })

    # @rbs node: Prism::Node
    #: (Prism::Node) -> String?
    def self.type(node)
      case node
      when Prism::IntegerNode then "::Integer"
      when Prism::FloatNode then "::Float"
      when Prism::StringNode, Prism::InterpolatedStringNode then "::String"
      when Prism::SymbolNode, Prism::InterpolatedSymbolNode then "::Symbol"
      when Prism::TrueNode, Prism::FalseNode then "bool"
      when Prism::NilNode then "nil"
      # What stands in it may be in doubt, and its class is not.
      when Prism::ArrayNode then "::Array[untyped]"
      when Prism::HashNode then "::Hash[untyped, untyped]"
      end
    end

    # The call with nothing left of what the checker said of its arguments
    # but the literals, and self, whose class the text gives
    # (SelfArguments) and no local changes.
    # @rbs call: Parameters::Call
    # @rbs literals: [Hash[Integer, String], Hash[String, String]]
    #: (Parameters::Call, [Hash[Integer, String], Hash[String, String]]) -> Parameters::Call
    def self.kept(call, literals)
      places, keys = literals
      call.with(
        arguments: call.arguments.each_with_index.map { |(node, type), at| [node, places.fetch(at, node == "self" ? type : "untyped")] },
        keywords: call.keywords.to_h { |key, _| [key, keys.fetch(key, "untyped")] }
      )
    end
  end
end
