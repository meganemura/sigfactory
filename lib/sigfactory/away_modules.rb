# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require "set"
require_relative "closed_world"
require_relative "facts"

module Sigfactory
  # The modules of the app whose code runs on no controller:
  #
  #     module Positionable
  #       def neighbours = public_send(list_name).to_a
  #     end
  #
  # A `send` on self by a computed name could run an action with no callback
  # in front of it, but only where self is a controller. The booted app says
  # where each method of a controller is written, so a module none of whose
  # methods a controller answers is in none of them.
  #
  # Code may still put a module on an object while it runs. So a module is
  # away only where the texts name it as the module they open, in front of a
  # longer name, or in an `include`, `extend`, or `prepend` with no receiver
  # outside any def, which the boot ran. A mixer that is given a module the
  # text does not name, in a def or on a receiver, leaves none away.
  #
  # It is pure: texts and the facts' controllers in. It knows Prism and
  # nothing of files or Rails.
  module AwayModules
    # The mixers that a class body calls.
    MIXING = %i[include extend prepend].freeze #: Array[Symbol]

    # What a text says of modules: the instance methods written in the body of
    # each, by its name, and the last names it uses in another way, nil in it
    # for a mixer that is given a module with no name.
    # @rbs!
    #   type seen = [Hash[String, Set[String]], Set[String?]]

    # @rbs trees: Array[Prism::Node]
    # @rbs controllers: Array[Facts::Controller]
    #: (Array[Prism::Node], Array[Facts::Controller]) -> Set[String]
    def self.names(trees, controllers)
      return Set.new if controllers.empty?

      defs = Hash.new { |hash, name| hash[name] = Set.new } #: Hash[String, Set[String]]
      used = Set.new #: Set[String?]
      trees.each { walk(_1, "", false, defs, used) }
      return Set.new if used.include?(nil)

      answered = controllers.flat_map { _1.defined.keys }.to_set
      defs.reject { |name, own| own.empty? || own.intersect?(answered) || used.include?(last(name)) }.keys.to_set
    end

    # The outermost modules of a tree that are among the names and open no
    # class, each with the name of what stands around it.
    # @rbs tree: Prism::Node
    # @rbs names: Set[String]
    # @rbs around: String
    #: (Prism::Node, Set[String], ?String) -> Array[[Prism::Node, String]]
    def self.nodes(tree, names, around = "")
      return [] if names.empty?

      name = around
      if tree.is_a?(Prism::ModuleNode) || tree.is_a?(Prism::ClassNode)
        name = opened(tree, around)
        return [[tree, around]] if names.include?(name) && !classes?(tree)
      end
      tree.compact_child_nodes.flat_map { nodes(_1, names, name) }
    end

    # @rbs node: Prism::Node
    #: (Prism::Node) -> bool
    def self.classes?(node) = node.is_a?(Prism::ClassNode) || node.is_a?(Prism::SingletonClassNode) || node.compact_child_nodes.any? { classes?(_1) }
    private_class_method :classes?

    # The name of the module that the node opens in the one around it.
    # @rbs node: Prism::ModuleNode | Prism::ClassNode
    # @rbs around: String
    #: (Prism::ModuleNode | Prism::ClassNode, String) -> String
    def self.opened(node, around)
      written = node.constant_path.slice
      written.start_with?("::") || around.empty? ? written.delete_prefix("::") : "#{around}::#{written}"
    end

    # Around is the name of the class or module around the node, and late
    # whether a def, a lambda, or a block of a method is, so that the node
    # may run after the boot.
    # @rbs node: Prism::Node
    # @rbs around: String
    # @rbs late: bool
    # @rbs defs: Hash[String, Set[String]]
    # @rbs used: Set[String?]
    #: (Prism::Node, String, bool, Hash[String, Set[String]], Set[String?]) -> void
    def self.walk(node, around, late, defs, used)
      case node
      when Prism::ModuleNode, Prism::ClassNode
        name = opened(node, around)
        defs[name] if node.is_a?(Prism::ModuleNode)
        walk(node.superclass, around, late, defs, used) if node.is_a?(Prism::ClassNode) && node.superclass
        walk(node.body, name, late, defs, used) if node.body
      when Prism::DefNode
        defs[around] << node.name.to_s if node.receiver.nil? && !late && defs.key?(around)
        node.compact_child_nodes.each { walk(_1, around, true, defs, used) }
      when Prism::ConstantReadNode, Prism::ConstantPathNode then used << node.name.to_s
      when Prism::StringNode, Prism::SymbolNode then used << last(node.unescaped.scrub)
      when Prism::CallNode then call(node, around, late, defs, used)
      when Prism::LambdaNode, Prism::BlockNode then node.compact_child_nodes.each { walk(_1, around, true, defs, used) }
      else node.compact_child_nodes.each { walk(_1, around, late, defs, used) }
      end
    end
    private_class_method :walk

    # @rbs node: Prism::CallNode
    # @rbs around: String
    # @rbs late: bool
    # @rbs defs: Hash[String, Set[String]]
    # @rbs used: Set[String?]
    #: (Prism::CallNode, String, bool, Hash[String, Set[String]], Set[String?]) -> void
    def self.call(node, around, late, defs, used)
      children = node.compact_child_nodes
      if !late && node.receiver.nil? && MIXING.include?(node.name)
        children -= [node.arguments].compact
      else
        used << nil if (ClosedWorld.handed_modules(node) || []).any? { |given| given.nil? || !constant?(given) }
      end
      if (block = node.block).is_a?(Prism::BlockNode) && ClosedWorld::BOOT_BLOCKS.include?(node.name)
        # A concern's own block runs when a class includes it.
        # What class_methods holds is no method of the objects.
        within = node.name == :class_methods ? "#{around}::ClassMethods" : around
        block.compact_child_nodes.each { walk(_1, within, late, defs, used) }
        children -= [block]
      end
      children.each { walk(_1, around, late, defs, used) }
    end
    private_class_method :call

    # @rbs node: Prism::Node
    #: (Prism::Node) -> bool
    def self.constant?(node) = node.is_a?(Prism::ConstantReadNode) || node.is_a?(Prism::ConstantPathNode)
    private_class_method :constant?

    # @rbs name: String
    #: (String) -> String
    def self.last(name) = name.split("::").last.to_s
    private_class_method :last
  end
end
