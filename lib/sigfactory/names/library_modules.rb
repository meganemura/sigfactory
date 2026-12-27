# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require "set"
require_relative "../trees"

module Sigfactory
  # Pure: the trees of the app's texts in, whether one of them hands on a
  # module of a library as a value (`mix(order, Comparable)`) out. The methods
  # of such a module stand in no text, so where code mixes a module that it is
  # handed into an object, any name may be one of them. A module of the texts
  # counts for the methods that it shows, and one that no text names comes
  # from outside of the project (ClosedWorld::OUTSIDE).
  #
  # A name counts where it stands as a value that code may hand on: an
  # argument, an element, or what a variable or a constant holds that is read
  # for itself, and not only for a name in it (`N = Library::Names; N::Order`).
  # It knows Prism and nothing of files.
  module LibraryModules
    # The questions about a class, which put nothing on an object, and
    # `prepend`, which the readers of mixins follow on a class.
    ASKS = %i[is_a? kind_of? instance_of? prepend === respond_to?].freeze #: Array[Symbol]
    # A name such as MAX_SIZE holds a plain value.
    PLAIN = /(?:\A|::)[A-Z][A-Z\d]*_[A-Z\d_]*\z/ #: Regexp

    # @rbs trees: Array[Prism::Node]
    #: (Array[Prism::Node]) -> bool
    def self.handed?(trees)
      own = Set.new #: Set[String]
      read = Set.new #: Set[Symbol]
      locals = trees.map do |tree|
        nodes = Trees.nodes(tree)
        asked = asked(nodes)
        names = Set.new #: Set[Symbol]
        nodes.each do |node|
          case node
          when Prism::ModuleNode, Prism::ClassNode, Prism::ConstantWriteNode then own << node.name.to_s
          when Prism::LocalVariableReadNode then names << node.name unless asked.include?(node)
          when Prism::ConstantReadNode, Prism::ConstantPathNode then read << (node.name || :"") unless asked.include?(node)
          end
        end
        names
      end
      trees.zip(locals).any? do |tree, names|
        Trees.nodes(tree).any? { |node| values(node, names || Set.new, read).any? { library?(_1, own) } }
      end
    end

    # The nodes that stand in front of a call or of a longer name.
    # @rbs nodes: Array[Prism::Node]
    #: (Array[Prism::Node]) -> Set[Prism::Node]
    def self.asked(nodes)
      found = Set.new.compare_by_identity #: Set[Prism::Node]
      nodes.each do |node|
        front = case node
                when Prism::CallNode then node.receiver
                when Prism::ConstantPathNode then node.parent
                end
        found << front if front
      end
      found
    end
    private_class_method :asked

    # What a node hands on, or gives a name that is read for itself.
    # @rbs node: Prism::Node
    # @rbs locals: Set[Symbol]
    # @rbs constants: Set[Symbol]
    #: (Prism::Node, Set[Symbol], Set[Symbol]) -> Array[Prism::Node]
    def self.values(node, locals, constants)
      case node
      when Prism::CallNode
        # An `include` on self stands in the class that its text opens.
        return [] if ASKS.include?(node.name) || (node.name == :include && node.receiver.nil?)

        node.arguments&.arguments || []
      when Prism::ArrayNode then node.elements
      when Prism::LocalVariableWriteNode then locals.include?(node.name) ? [node.value] : []
      when Prism::ConstantWriteNode then constants.include?(node.name) ? [node.value] : []
      when Prism::InstanceVariableWriteNode, Prism::AssocNode then [node.value]
      else []
      end
    end
    private_class_method :values

    # @rbs node: Prism::Node
    # @rbs own: Set[String]
    #: (Prism::Node, Set[String]) -> bool
    def self.library?(node, own)
      return false unless node.is_a?(Prism::ConstantReadNode) || node.is_a?(Prism::ConstantPathNode)

      !own.include?(node.name.to_s) && !ruby_class?(node.slice)
    end
    private_class_method :library?

    # Whether Ruby itself holds a class, or a value that is no module, under
    # the name.
    # @rbs name: String
    #: (String) -> bool
    def self.ruby_class?(name)
      !Object.const_get(name).instance_of?(Module)
    rescue NameError
      name.match?(PLAIN)
    end
    private_class_method :ruby_class?
  end
end
