# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require "set"
require_relative "names/literal_names"
require_relative "loaders"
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
    # What calls a method by a name.
    CALLERS = [*LiteralNames::SENDS, :try, :try!].freeze #: Array[Symbol]
    # What writes rows that hold no object.
    ROWS = %i[insert insert! insert_all insert_all! upsert upsert_all].freeze #: Array[Symbol]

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
      @trees.each { |path, nodes| return path if loaded?(nodes) || handed?(nodes) }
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

    # Whether a text lets a loader build an OpenStruct from data.
    # @rbs nodes: Array[Prism::Node]
    #: (Array[Prism::Node]) -> bool
    def loaded?(nodes)
      loaders = Loaders.new(Set["OpenStruct"])
      quiet = Set.new #: Set[Prism::Node]
      quiet.compare_by_identity
      nodes.any? do |node|
        quiet << (node.receiver || node) if node.is_a?(Prism::CallNode) && apart?(node, nodes)
        loaders.builds?(node) && !quiet.include?(node) && !(node.is_a?(Prism::CallNode) && apart?(node, nodes))
      end
    end

    # Whether a call of a loader hands on no object that data names: a dump,
    # a load of what a dump of an object gives, and rows for tables.
    # @rbs call: Prism::CallNode
    # @rbs nodes: Array[Prism::Node]
    #: (Prism::CallNode, Array[Prism::Node]) -> bool
    def apart?(call, nodes)
      return true if dump?(call)
      return dump?(call.arguments&.arguments&.first) if call.name == :load && call.receiver&.slice == "Marshal"

      block = call.block
      call.name == :load_stream && Loaders.yaml?(call.receiver) && block.is_a?(Prism::BlockNode) && rows?(call, block, nodes)
    end

    # @rbs node: Prism::Node?
    #: (Prism::Node?) -> bool
    def dump?(node) = node.is_a?(Prism::CallNode) && node.name == :dump && node.receiver&.slice == "Marshal"

    # Whether a block only reads keys of the document that it is given, and
    # hands what it reads to a table or takes a class by it.
    # @rbs call: Prism::CallNode
    # @rbs block: Prism::BlockNode
    # @rbs nodes: Array[Prism::Node]
    #: (Prism::CallNode, Prism::BlockNode, Array[Prism::Node]) -> bool
    def rows?(call, block, nodes)
      parameters = block.parameters
      own = parameters.is_a?(Prism::BlockParametersNode) ? parameters.parameters : nil
      name = own&.requireds&.first
      return false unless name.is_a?(Prism::RequiredParameterNode) && own&.compact_child_nodes&.one?

      inside = EveryValue.nodes(block)
      parents = {} #: Hash[Prism::Node, Prism::Node]
      parents.compare_by_identity
      nodes.each { |node| node.compact_child_nodes.each { parents[_1] = node } }
      return false unless parents[call].is_a?(Prism::StatementsNode)

      inside.none? { |node| node != name && KeptObjects.written(node) == name.name } && inside.all? do |node|
        next true unless node.is_a?(Prism::LocalVariableReadNode) && node.name == name.name

        read = parents[node]
        next false unless read.is_a?(Prism::CallNode) && read.name == :[] && read.receiver.equal?(node)

        above = parents[read]
        next above.name == :constantize && above.receiver.equal?(read) if above.is_a?(Prism::CallNode)

        writer = parents[above] if above.is_a?(Prism::ArgumentsNode)
        writer.is_a?(Prism::CallNode) && ROWS.include?(writer.name)
      end
    end

    # @rbs node: Prism::Node
    #: (Prism::Node) -> bool
    def struct?(node) = (node.is_a?(Prism::ConstantReadNode) || node.is_a?(Prism::ConstantPathNode)) && node.name == :OpenStruct

    # The variables and constants that every text gives only a new Hash or
    # Array, and ENV, which is Ruby's own, where no text gives it anything.
    #: () -> Set[Symbol]
    def collections
      plain = Set[:ENV] #: Set[Symbol]
      other = Set.new #: Set[Symbol]
      @trees.each_value do |nodes|
        nodes.each do |node|
          case node
          when Prism::LocalVariableWriteNode, Prism::InstanceVariableWriteNode, Prism::ConstantWriteNode then (collection?(node.value) ? plain : other) << node.name
          when Prism::InstanceVariableOrWriteNode, Prism::InstanceVariableAndWriteNode, Prism::InstanceVariableOperatorWriteNode, Prism::InstanceVariableTargetNode,
               Prism::ConstantOrWriteNode, Prism::ConstantAndWriteNode, Prism::ConstantOperatorWriteNode, Prism::ConstantTargetNode then other << node.name
          when Prism::ConstantPathWriteNode, Prism::ConstantPathOrWriteNode, Prism::ConstantPathAndWriteNode, Prism::ConstantPathOperatorWriteNode then node.target.name&.then { other << _1 }
          when Prism::ConstantPathTargetNode then node.name&.then { other << _1 }
          when Prism::ClassNode, Prism::ModuleNode then other << node.name
          # `const_set(:ENV, made)` gives a constant by its name.
          when Prism::SymbolNode, Prism::StringNode then (name = node.unescaped).valid_encoding? && name.match?(/\A[[:upper:]][[:word:]]*\z/) && other << name.to_sym
          else (name = KeptObjects.written(node)) && other << name
          end
        end
      end
      plain - other
    end

    # Whether every text leaves `ENV` as Ruby made it, by a write of the
    # constant or by its name, as `stub_const("ENV", double)` spells it.
    #: () -> bool
    def ruby?
      @trees.each_value.none? do |nodes|
        nodes.any? do |node|
          case node
          when Prism::StringNode, Prism::SymbolNode then node.unescaped == "ENV"
          when Prism::ConstantWriteNode, Prism::ConstantOrWriteNode, Prism::ConstantAndWriteNode, Prism::ConstantOperatorWriteNode,
               Prism::ConstantTargetNode, Prism::ConstantPathTargetNode, Prism::ConstantPathNode, Prism::ClassNode, Prism::ModuleNode
            node.name == :ENV
          else false
          end
        end
      end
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
        name = given.first
        return false unless CALLERS.include?(node.name) && name && Outline.spelled(name).nil?

        given.size > 1 || name.is_a?(Prism::SplatNode) || name.is_a?(Prism::ForwardingArgumentsNode)
      # `method(:[]=)`; a call that spells it so writes by a name in hand too.
      when Prism::SymbolNode, Prism::StringNode then node.unescaped == "[]="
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
    # given nothing else, or the hash that the block of Hash.new is given. So
    # is `ENV`, unless a text gives the name another object.
    # @rbs node: Prism::Node?
    # @rbs nodes: Array[Prism::Node]
    #: (Prism::Node?, Array[Prism::Node]) -> bool
    def own?(node, nodes)
      case node
      when Prism::ConstantReadNode then @names.include?(node.name) || (node.name == :ENV && ruby?)
      when Prism::InstanceVariableReadNode then @names.include?(node.name)
      when Prism::LocalVariableReadNode
        return true if @names.include?(node.name)

        nodes.any? do |each|
          next false unless each.is_a?(Prism::CallNode) && collection?(each) && (block = each.block).is_a?(Prism::BlockNode)

          parameters = block.parameters
          first = parameters.is_a?(Prism::BlockParametersNode) ? parameters.parameters&.requireds&.first : nil
          first.is_a?(Prism::RequiredParameterNode) && first.name == node.name && EveryValue.nodes(block).none? { !_1.equal?(first) && KeptObjects.written(_1) == node.name } && block.location.start_offset <= node.location.start_offset && node.location.end_offset <= block.location.end_offset
        end
      else false
      end
    end
  end
end
