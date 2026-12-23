# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require "set"
require_relative "literal_names"
require_relative "outline"

module Sigfactory
  # Finds a text that may give an OpenStruct a name that no text writes out,
  # as `JSON.parse(text, object_class: OpenStruct)` does: the struct answers
  # each name it is given, `nil?` too. `OpenStruct.new(page: 1)` alone gives
  # it none, as long as no text writes to an object by a name in hand.
  #
  # Pure: the nodes of each text in, a path out. It lists the uses that give
  # no name, so any other use counts. It knows Prism and nothing of files.
  class StructNames
    # @rbs @trees: Hash[String, Array[Prism::Node]]
    # @rbs @names: Set[Symbol]

    # @rbs trees: Hash[String, Array[Prism::Node]]
    #: (Hash[String, Array[Prism::Node]]) -> void
    def initialize(trees)
      @trees = trees
      @names = Set.new #: Set[Symbol]
    end

    # The path of the first such text.
    #: () -> String?
    def place
      @trees.each { |path, nodes| return path if handed?(nodes) }
      return if @trees.none? { |_, nodes| nodes.any? { struct?(_1) } }

      @names = collections
      @trees.find { |_, nodes| nodes.any? { written?(_1, nodes) } }&.first
    end

    private

    # Whether a text uses the class other than to make a struct with its names
    # written out.
    # @rbs nodes: Array[Prism::Node]
    #: (Array[Prism::Node]) -> bool
    def handed?(nodes)
      made = nodes.filter_map do |node|
        next unless node.is_a?(Prism::CallNode) && node.name == :new && (receiver = node.receiver) && struct?(receiver) && node.block.nil?

        receiver.object_id if (node.arguments&.arguments || []).all? { |given| (given.is_a?(Prism::KeywordHashNode) || given.is_a?(Prism::HashNode)) && given.elements.all? { _1.is_a?(Prism::AssocNode) && Outline.spelled(_1.key) } }
      end
      nodes.any? do |node|
        next !made.include?(node.object_id) if struct?(node)

        (node.is_a?(Prism::StringNode) || node.is_a?(Prism::SymbolNode)) && node.unescaped.include?("OpenStruct")
      end
    end

    # @rbs node: Prism::Node
    #: (Prism::Node) -> bool
    def struct?(node) = (node.is_a?(Prism::ConstantReadNode) || node.is_a?(Prism::ConstantPathNode)) && node.name == :OpenStruct

    # The variables that every text gives only a new Hash or Array.
    #: () -> Set[Symbol]
    def collections
      plain = Set.new #: Set[Symbol]
      other = Set.new #: Set[Symbol]
      @trees.each_value do |nodes|
        nodes.each do |node|
          case node
          when Prism::LocalVariableWriteNode, Prism::InstanceVariableWriteNode then (collection?(node.value) ? plain : other) << node.name
          when Prism::InstanceVariableOrWriteNode, Prism::InstanceVariableAndWriteNode, Prism::InstanceVariableOperatorWriteNode, Prism::InstanceVariableTargetNode then other << node.name
          else (name = KeptObjects.written(node)) && other << name
          end
        end
      end
      plain - other
    end

    # @rbs node: Prism::Node
    #: (Prism::Node) -> bool
    def collection?(node)
      return true if node.is_a?(Prism::HashNode) || node.is_a?(Prism::ArrayNode)
      return false unless node.is_a?(Prism::CallNode) && node.name == :new

      receiver = node.receiver
      receiver.is_a?(Prism::ConstantReadNode) && %i[Hash Array].include?(receiver.name)
    end

    # Whether a node writes to an object by a name in hand: `row[key] = 1` or
    # `row.send(name, 1)`.
    # @rbs node: Prism::Node
    # @rbs nodes: Array[Prism::Node]
    #: (Prism::Node, Array[Prism::Node]) -> bool
    def written?(node, nodes)
      case node
      when Prism::IndexOperatorWriteNode, Prism::IndexOrWriteNode, Prism::IndexAndWriteNode, Prism::IndexTargetNode then key?(node.arguments) && !own?(node.receiver, nodes)
      when Prism::CallNode
        return key?(node.arguments) && !own?(node.receiver, nodes) if node.name == :[]=

        given = node.arguments&.arguments || []
        LiteralNames::SENDS.include?(node.name) && given.size > 1 && Outline.spelled(given.fetch(0)).nil?
      else false
      end
    end

    # Whether the key of an index is one that the text does not write out.
    # @rbs arguments: Prism::ArgumentsNode?
    #: (Prism::ArgumentsNode?) -> bool
    def key?(arguments)
      key = arguments&.arguments&.first
      !key.is_a?(Prism::IntegerNode) && (key.nil? || Outline.spelled(key).nil?)
    end

    # Whether an object is a Hash or an Array for sure: a variable that is
    # given nothing else, or the hash that the block of Hash.new is given.
    # @rbs node: Prism::Node?
    # @rbs nodes: Array[Prism::Node]
    #: (Prism::Node?, Array[Prism::Node]) -> bool
    def own?(node, nodes)
      case node
      when Prism::InstanceVariableReadNode then @names.include?(node.name)
      when Prism::LocalVariableReadNode
        return true if @names.include?(node.name)

        nodes.any? do |each|
          next false unless each.is_a?(Prism::CallNode) && collection?(each) && (block = each.block).is_a?(Prism::BlockNode)

          parameters = block.parameters
          first = parameters.is_a?(Prism::BlockParametersNode) ? parameters.parameters&.requireds&.first : nil
          first.is_a?(Prism::RequiredParameterNode) && first.name == node.name && block.location.start_offset <= node.location.start_offset && node.location.end_offset <= block.location.end_offset
        end
      else false
      end
    end
  end
end
