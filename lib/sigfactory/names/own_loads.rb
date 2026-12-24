# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require "set"
require_relative "../parameters"

module Sigfactory
  # The calls of `load` that run a method of the app, and no file:
  #
  #     class Import
  #       def run(path) = load(path)
  #
  #       def load(path) = File.read(path)
  #     end
  #
  # Kernel#load stands behind every class, so a def of the name in the class
  # of self answers ahead of it. That holds for a call with no receiver, or on
  # self, in a def of a class body that has such a def beside it, or whose
  # superclass has one wherever the texts open it. The def must be one that
  # super leaves alone, since the class above may be Kernel's. A block may run
  # on another object, but for those of the iterators, and a module's methods
  # may run on an object of any class.
  #
  # It is pure: trees in, nodes out. It knows Prism and nothing of files.
  class OwnLoads
    NAME = :load #: Symbol

    # The calls that may take a method away from a class.
    REMOVERS = %i[remove_method undef_method].freeze #: Array[Symbol]

    # The calls that a name may be given to and leave its method as it is.
    HARMLESS = %i[private protected public private_class_method respond_to? receive stubs expects send __send__ public_send ==].freeze #: Array[Symbol]

    # A call of load, with the class around it by its full name, the names
    # of the superclass that the class statement writes, and the side its def
    # is on.
    Place = Data.define(
      :node, #: Prism::CallNode
      :body, #: Prism::ClassNode
      :singleton #: bool
    )

    # @rbs trees: Array[Prism::Node]
    #: (Array[Prism::Node]) -> void
    def initialize(trees)
      @places = [] #: Array[Place]
      @classes = Hash.new { |found, name| found[name] = [] } #: Hash[String, Array[Prism::ClassNode]]
      @said = Set.new.compare_by_identity #: Set[Prism::Node]
      @removed = false #: bool
      trees.each { read(_1, nil, nil, nil) }
    end

    # @rbs @places: Array[Place]
    # @rbs @classes: Hash[String, Array[Prism::ClassNode]]
    # @rbs @said: Set[Prism::Node]
    # @rbs @removed: bool

    # The calls that reach a def of the app.
    #: () -> Set[Prism::Node]
    def calls
      found = Set.new.compare_by_identity #: Set[Prism::Node]
      return found if @removed

      @places.each { found << _1.node if answers?(_1.body, _1.singleton) }
      found
    end

    private

    # @rbs node: Prism::Node
    # @rbs body: Prism::ClassNode? -- the class statement around it, nil where self is unknown
    # @rbs side: bool? -- whether the def around it is on the class itself, nil outside one
    # @rbs own: bool? -- whether the node is in `class << self` of the class
    #: (Prism::Node, Prism::ClassNode?, bool?, bool?) -> void
    def read(node, body, side, own)
      case node
      when Prism::ClassNode
        @classes[node.name.to_s] << node
        body = node
        side = own = nil
      when Prism::ModuleNode, Prism::LambdaNode then body = side = own = nil
      when Prism::SingletonClassNode
        body = nil unless node.expression.is_a?(Prism::SelfNode) && side.nil? && !own
        own = true
      when Prism::DefNode
        # A def in a def is on whatever self is then.
        body = nil if !side.nil? || !(node.receiver.nil? || (node.receiver.is_a?(Prism::SelfNode) && !own))
        side = own || !node.receiver.nil?
      # The name anywhere else may be one that is undefined, or that an alias
      # gives Kernel's method.
      when Prism::SymbolNode, Prism::StringNode then @removed ||= node.unescaped == "load" && !@said.include?(node)
      when Prism::AssocNode then @said << node.key
      when Prism::CallNode
        given = node.arguments&.arguments || []
        @said.merge(given) if HARMLESS.include?(node.name)
        @removed ||= REMOVERS.include?(node.name) && !given.all? { |each| each.is_a?(Prism::SymbolNode) || each.is_a?(Prism::StringNode) }
        @places << Place.new(node:, body:, singleton: side) if node.name == NAME && !body.nil? && !side.nil? && (node.receiver.nil? || node.receiver.is_a?(Prism::SelfNode))
        if node.block.is_a?(Prism::BlockNode) && !Parameters::ITERATORS.include?(node.name.name)
          node.compact_child_nodes.each { |child| read(child, child.equal?(node.block) ? nil : body, side, own) }
          return
        end
      end
      node.compact_child_nodes.each { read(_1, body, side, own) }
    end

    # Whether the class, or one above it, defines the name for the side.
    # @rbs body: Prism::ClassNode
    # @rbs singleton: bool
    # @rbs seen: Array[String]
    #: (Prism::ClassNode, bool, ?Array[String]) -> bool
    def answers?(body, singleton, seen = [])
      return true if defines?(body.body, singleton)

      above = body.superclass
      return false unless above.is_a?(Prism::ConstantReadNode) || above.is_a?(Prism::ConstantPathNode)

      # Any class of the last name may be the one, so each must answer.
      name = above.slice.split("::").last.to_s
      candidates = @classes.fetch(name, [])
      !seen.include?(name) && candidates.any? && candidates.all? { answers?(_1, singleton, seen + [name]) }
    end

    # Whether a class body has a def of the name that calls no super, as a
    # statement of its own or handed to a call that says who may call it.
    # @rbs body: Prism::Node?
    # @rbs singleton: bool
    #: (Prism::Node?, bool) -> bool
    def defines?(body, singleton)
      return false unless body.is_a?(Prism::StatementsNode)

      body.body.any? do |each|
        case each
        when Prism::DefNode then each.name == NAME && (singleton ? each.receiver.is_a?(Prism::SelfNode) : each.receiver.nil?) && !supers?(each)
        when Prism::SingletonClassNode then singleton && each.expression.is_a?(Prism::SelfNode) && defines?(each.body, false)
        when Prism::CallNode
          %i[private protected public private_class_method].include?(each.name) && each.receiver.nil? && (each.arguments&.arguments || []).any? do |given|
            given.is_a?(Prism::DefNode) && given.name == NAME && (singleton ? given.receiver.is_a?(Prism::SelfNode) : given.receiver.nil?) && !supers?(given)
          end
        else false
        end
      end
    end

    # @rbs node: Prism::Node
    #: (Prism::Node) -> bool
    def supers?(node) = node.is_a?(Prism::SuperNode) || node.is_a?(Prism::ForwardingSuperNode) || node.compact_child_nodes.any? { supers?(_1) }
  end
end
