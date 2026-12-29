# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require "set"
require_relative "../trees"

module Sigfactory
  # Pure: the trees of the app's texts and the calls and defs that a reader of
  # them found in, the values that code gives a member of a `Data` out, or nil
  # where the texts do not show each of them:
  #
  #   Hook = Data.define(:name, :block)
  #   Hook.new(name: "late", block:)
  #
  # BlockSymbols asks it where a block is kept in such an object and runs
  # later (`object.instance_exec(&hook.block)`). A `new` counts on the name of
  # the class, on a name below it, and on self in one of them, so a text that
  # holds the class as a value, or spells its name, settles nothing.
  # It knows Prism and nothing of files.
  class DataMembers
    # The calls with a member's name that make no member of it.
    READS = %i[[] fetch dig key? respond_to? slice except delete].freeze #: Array[Symbol]
    # The calls on a class that may hand it on.
    HANDS_ON = %i[then tap itself method public_method dup clone allocate send __send__ public_send try instance_eval instance_exec class_eval class_exec].freeze #: Array[Symbol]
    # The calls that make a class from a block.
    MAKERS = %w[Data Struct Class].freeze #: Array[String]

    # @rbs @trees: Array[Prism::Node]
    # @rbs @calls: Hash[Symbol, Array[[Prism::CallNode, Prism::Node]]]
    # @rbs @spelled: Set[String]
    # @rbs @initializers: Array[Prism::DefNode]
    # @rbs @members: Hash[String, Array[[Prism::CallNode, Integer]]]
    # @rbs @others: Hash[String, Array[Symbol]] -- the other calls that take the name, by the name
    # @rbs @bodies: Hash[Prism::Node, Prism::Node] -- the class body around each def and call
    # @rbs @handed: Array[Symbol]?
    # @rbs @named: Array[[Prism::Node, Symbol]] -- each value that a constant holds, and each superclass, with the name of the class

    # @rbs trees: Array[Prism::Node]
    # @rbs calls: Hash[Symbol, Array[[Prism::CallNode, Prism::Node]]]
    # @rbs initializers: Array[Prism::DefNode]
    # @rbs spelled: Set[String]
    #: (Array[Prism::Node], calls: Hash[Symbol, Array[[Prism::CallNode, Prism::Node]]], initializers: Array[Prism::DefNode], spelled: Set[String]) -> void
    def initialize(trees, calls:, initializers:, spelled:)
      @trees = trees
      @calls = calls
      @initializers = initializers
      @spelled = spelled
      @members = Hash.new { |held, name| held[name] = [] }
      @others = Hash.new { |held, name| held[name] = [] }
      @bodies = {}
      @bodies.compare_by_identity
      @named = []
      trees.each { index(_1) }
    end

    # @rbs name: String
    #: (String) -> bool
    def member?(name) = @members.key?(name)

    # Each value that code gives the member, with the def or the text around
    # it, nil where the name is no member or one of them is not shown.
    # @rbs name: String
    #: (String) -> Array[[Prism::Node, Prism::Node]]?
    def values(name)
      return if !@members.key?(name) || (@others.key?(name) && (@others[name] - READS).any?)

      found = [] #: Array[[Prism::Node, Prism::Node]]
      @members[name].each do |made, place|
        family = family(made)
        # A def of its own `initialize` may give the member another value.
        return if family.empty? || kept?(family) || @initializers.any? { on?(@bodies[_1], made, family) }

        [:new, :[], :with].each do |by|
          next unless @calls.key?(by)

          @calls[by].each do |call, within|
            next unless by == :with || makes?(call, made, family)

            given = given(call, name, by == :with ? nil : place) or return
            found.concat(given.map { [_1, within] })
          end
        end
      end
      found
    end

    private

    # @rbs tree: Prism::Node
    #: (Prism::Node) -> void
    def index(tree)
      pending = [[tree, nil]] #: Array[[Prism::Node, Prism::Node?]]
      pending.each do |node, body|
        inside = body
        case node
        when Prism::ConstantWriteNode then @named << [node.value, node.name]
        when Prism::ClassNode
          inside = node
          superclass = node.superclass
          @named << [superclass, last(node)] if superclass
        when Prism::ModuleNode then inside = node
        when Prism::SingletonClassNode then inside = node unless node.expression.is_a?(Prism::SelfNode)
        when Prism::DefNode then @bodies[node] = body if body
        when Prism::CallNode
          inside = node if node.block.is_a?(Prism::BlockNode) && MAKERS.include?(receiver(node))
          @bodies[node] = inside if inside
          members(node)
        end
        node.compact_child_nodes.each { pending << [_1, inside] }
      end
    end

    # @rbs call: Prism::CallNode
    #: (Prism::CallNode) -> void
    def members(call)
      made = call.name == :define && receiver(call) == "Data"
      (call.arguments&.arguments || []).each_with_index do |each, place|
        next unless each.is_a?(Prism::SymbolNode) || each.is_a?(Prism::StringNode)

        made ? @members[each.unescaped] << [call, place] : @others[each.unescaped] << call.name
      end
    end

    # The values that one call gives the member, nil where it may give one
    # that it does not show.
    # @rbs call: Prism::CallNode
    # @rbs name: String
    # @rbs place: Integer?
    #: (Prism::CallNode, String, Integer?) -> Array[Prism::Node]?
    def given(call, name, place)
      arguments = call.arguments&.arguments || []
      return if arguments.any? { _1.is_a?(Prism::SplatNode) || _1.is_a?(Prism::ForwardingArgumentsNode) }

      found = [] #: Array[Prism::Node]
      last = arguments.last
      if last.is_a?(Prism::KeywordHashNode)
        last.elements.each do |each|
          return unless each.is_a?(Prism::AssocNode) && (key = each.key).is_a?(Prism::SymbolNode)

          found << each.value if key.unescaped == name
        end
      end
      at = place && arguments[place]
      found << at if at && !at.is_a?(Prism::KeywordHashNode)
      found
    end

    # Whether a call may make an object of the class that a Data.define made,
    # or of one below it, none of which the texts hand on as a value.
    # @rbs call: Prism::CallNode
    # @rbs made: Prism::CallNode
    # @rbs family: Array[Symbol]
    #: (Prism::CallNode, Prism::CallNode, Array[Symbol]) -> bool
    def makes?(call, made, family)
      receiver = call.receiver
      return family.include?(receiver.name) if receiver.is_a?(Prism::ConstantReadNode) || receiver.is_a?(Prism::ConstantPathNode)
      return false unless receiver.nil? || receiver.is_a?(Prism::SelfNode)

      on?(@bodies[call], made, family)
    end

    # Whether self in a body may be one of the classes.
    # @rbs body: Prism::Node?
    # @rbs made: Prism::CallNode
    # @rbs family: Array[Symbol]
    #: (Prism::Node?, Prism::CallNode, Array[Symbol]) -> bool
    def on?(body, made, family)
      return body.equal?(made) if body.is_a?(Prism::CallNode) && body.name == :define
      return true unless body.is_a?(Prism::ClassNode)

      above = family.dup
      above.each do |name|
        @named.each do |value, other|
          held = constant(value) if other == name
          above << held if held && !above.include?(held)
        end
      end
      above.include?(last(body))
    end

    # Whether a text may hold one of the classes as a value, which a call on
    # another receiver may then make an object of.
    # @rbs family: Array[Symbol]
    #: (Array[Symbol]) -> bool
    def kept?(family)
      family.any? { @spelled.include?(_1.name) } || @calls.key?(:constants) || !(family & handed).empty?
    end

    # The constants that stand for themselves in some place, and not in front
    # of a call or a name.
    #: () -> Array[Symbol]
    def handed
      @handed ||= @trees.flat_map do |tree|
        nodes = Trees.nodes(tree)
        asked = Set.new.compare_by_identity #: Set[Prism::Node?]
        nodes.each do |node|
          case node
          when Prism::CallNode then asked << node.receiver unless HANDS_ON.include?(node.name)
          when Prism::ConstantPathNode then asked << node.parent
          when Prism::ClassNode then asked << node.constant_path << node.superclass
          when Prism::ConstantWriteNode then asked << node.value
          end
        end
        nodes.filter_map { |node| constant(node) unless asked.include?(node) }
      end.uniq
    end

    # The names of the class that a Data.define made, and of each one below.
    # @rbs made: Prism::CallNode
    #: (Prism::CallNode) -> Array[Symbol]
    def family(made)
      names = @named.filter_map { |value, name| name if value.equal?(made) }
      names.each do |name|
        @named.each { |value, other| names << other if constant(value) == name && !names.include?(other) }
      end
      names
    end

    # The last name of a constant that is read.
    # @rbs value: Prism::Node
    #: (Prism::Node) -> Symbol?
    def constant(value)
      value.name if value.is_a?(Prism::ConstantReadNode) || value.is_a?(Prism::ConstantPathNode)
    end

    # @rbs node: Prism::ClassNode
    #: (Prism::ClassNode) -> Symbol
    def last(node) = node.constant_path.slice.split("::").last.to_s.to_sym

    # @rbs call: Prism::CallNode
    #: (Prism::CallNode) -> String?
    def receiver(call) = call.receiver&.slice&.delete_prefix("::")
  end
end
