# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require_relative "../trees"
require_relative "app_paths"

module Sigfactory
  # The names that a block's parameter holds where the block runs over a list
  # of symbols written there, as in
  #
  #   %i[open close].each { |name| public name }
  #
  # Pure: a tree in, the symbols of each such read by its offset out. It takes
  # one form: a literal list of symbols alone, `each` with nothing given, and a
  # block with one plain parameter that holds no other block and nothing that
  # may write the parameter. A symbol cannot be changed in place, as a string
  # can. What Array#each runs is Ruby's own unless a text gives Array another
  # one, which `each_changed?` asks of a tree: the caller asks it of every text.
  # It knows Prism and nothing of files, Steep, or Rails.
  module ListedNames
    # The calls that may write a local of the frame they stand in, or hand it on.
    FRAMES = %i[binding eval instance_eval class_eval module_eval instance_exec class_exec module_exec local_variable_set lambda proc].to_set.freeze #: Set[Symbol]
    # What is no read of a local, but another frame or a write.
    OTHERS = [Prism::BlockNode, Prism::LambdaNode, Prism::DefNode, Prism::ClassNode, Prism::ModuleNode, Prism::SingletonClassNode, Prism::LocalVariableWriteNode, Prism::LocalVariableTargetNode,
              Prism::LocalVariableOperatorWriteNode, Prism::LocalVariableOrWriteNode, Prism::LocalVariableAndWriteNode].freeze #: Array[singleton(Prism::Node)]

    # @rbs tree: Prism::Node
    #: (Prism::Node) -> Hash[Integer, Array[String]]
    def self.reads(tree)
      Trees.once(tree, :listed_names) do
        Trees.nodes(tree).each_with_object({}) do |node, found| #$ Hash[Integer, Array[String]]
          next unless node.is_a?(Prism::CallNode) && node.name == :each && node.arguments.nil? && !node.safe_navigation? && (block = node.block).is_a?(Prism::BlockNode)

          names = symbols(node.receiver)
          name = parameter(block)
          inside = [block.body].compact #: Array[Prism::Node]
          inside.each { inside.concat(_1.compact_child_nodes) }
          next if names.nil? || name.nil? || inside.any? { |each| other?(each) }

          inside.each { |each| found[each.location.start_offset] = names if each.is_a?(Prism::LocalVariableReadNode) && each.name == name && each.depth.zero? }
        end
      end
    end

    # The symbols of a list written out, nil where an element is anything else.
    # @rbs list: Prism::Node?
    #: (Prism::Node?) -> Array[String]?
    def self.symbols(list)
      return unless list.is_a?(Prism::ArrayNode) && !list.elements.empty?

      names = list.elements.map { |each| each.unescaped if each.is_a?(Prism::SymbolNode) }
      names.compact if names.all?
    end
    private_class_method :symbols

    # The one plain parameter of a block.
    # @rbs block: Prism::BlockNode
    #: (Prism::BlockNode) -> Symbol?
    def self.parameter(block)
      given = block.parameters
      return unless given.is_a?(Prism::BlockParametersNode) && given.locals.empty? && (inside = given.parameters)

      first = inside.requireds.first
      first.name if inside.compact_child_nodes.size == 1 && first.is_a?(Prism::RequiredParameterNode)
    end
    private_class_method :parameter

    # @rbs node: Prism::Node
    #: (Prism::Node) -> bool
    def self.other?(node) = OTHERS.any? { node.is_a?(_1) } || (node.is_a?(Prism::CallNode) && (FRAMES.include?(node.name) || node.block.is_a?(Prism::BlockArgumentNode)))
    private_class_method :other?

    # The first node by which a tree may give Array another `each`: the class
    # opened, a refinement or a second name of it, or a call on it that gives
    # it methods. A module that Array includes stands behind its own methods.
    # @rbs tree: Prism::Node
    #: (Prism::Node) -> Prism::Node?
    def self.each_changed(tree)
      Trees.once(tree, :each_changed) do
        Trees.nodes(tree).find do |node|
          case node
          when Prism::ClassNode, Prism::ModuleNode then array?(node.constant_path)
          when Prism::SingletonClassNode then array?(node.expression)
          when Prism::ConstantWriteNode, Prism::ConstantPathWriteNode, Prism::LocalVariableWriteNode, Prism::InstanceVariableWriteNode then array?(node.value)
          when Prism::CallNode
            given = node.arguments&.arguments || []
            (array?(node.receiver) && ((AppPaths::OPENERS + AppPaths::STUBS) - %i[include extend]).include?(node.name)) ||
              ((node.name == :refine || AppPaths::FOR.include?(node.name)) && given.any? { array?(_1) }) ||
              (node.name == :const_get && given.any? { (_1.is_a?(Prism::SymbolNode) || _1.is_a?(Prism::StringNode)) && _1.unescaped == "Array" })
          else false
          end
        end
      end
    end

    # @rbs node: Prism::Node?
    #: (Prism::Node?) -> bool
    def self.array?(node) = (node.is_a?(Prism::ConstantReadNode) || node.is_a?(Prism::ConstantPathNode)) && node.slice.delete_prefix("::") == "Array"
    private_class_method :array?
  end
end
