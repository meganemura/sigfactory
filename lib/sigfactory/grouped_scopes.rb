# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require_relative "scope_bodies"

module Sigfactory
  # Where the checked code may group a relation out of a signature's sight:
  # by merge! of a grouped relation, or by a class method of a model run
  # inside one. A relation hands a name it does not answer to its
  # model with itself as the model's scope, so `Order.group(:status).total`
  # runs `def self.total = count` where count counts by the group and gives
  # a Hash. The text of such a call names no scoping.
  #
  # A value counts as grouped where its text is a chain that starts a group
  # and goes on with query methods, or one that starts from a name of such
  # a value: a local of the same def, an instance variable of the same
  # file, or a method or named scope, by name alone, whose body ends with
  # one. A relation handed on as an argument, in a collection, or by a
  # computed name is not followed.
  #
  # Knows Prism and nothing of Rails, files, or Steep: texts in, the first
  # path that holds such a call out.
  module GroupedScopes
    # The name the writes of a run hold such a call under. No method and no
    # variable is spelled so.
    KEY = "a grouped scope" #: String

    GROUPS = %w[group regroup].freeze #: Array[String]

    # The calls that hand the group of their receiver on. unscope may drop
    # it, and taking it as kept only takes a type away.
    KEEPS = (ScopeBodies::RELATION + %w[merge extending having load reload spawn tap load_async]).freeze #: Array[String]

    # The first path that calls a class method on a grouped relation, or
    # merges one into a relation in place.
    # @rbs texts: Hash[String, String]
    #: (Hash[String, String]) -> String?
    def self.found(texts)
      return nil unless texts.each_value.any? { |text| GROUPS.any? { text.include?(_1) } }

      trees = texts.transform_values { Prism.parse(_1).value }
      class_methods = trees.values.flat_map { |tree| all(tree).flat_map { on_the_class(_1) } }.to_set

      # Each def is read with its own locals, and the rest of a file, its
      # blocks included, as one more.
      parts = trees.flat_map { |path, tree| [tree, *all(tree).select { _1.is_a?(Prism::DefNode) }].map { |part| [path, part, inside(part)] } } #: Array[[String, Prism::Node, Array[Prism::Node]]]
      grouped = Hash.new { |held, place| held[place] = Set.new } #: Hash[String, Set[String]]
      loop do
        before = grouped.each_value.sum(&:size)
        parts.each { |path, part, nodes| hold(grouped, path, part, nodes) }
        break if grouped.each_value.sum(&:size) == before
      end
      parts.each do |path, part, nodes|
        names = names_in(grouped, path, part)
        return path if nodes.any? do |node|
          next false unless node.is_a?(Prism::CallNode) && node.receiver

          (class_methods.include?(node.name.to_s) && grouped?(node.receiver, names, grouped["methods"])) ||
            (node.name == :merge! && grouped?(node.arguments&.arguments&.first, names, grouped["methods"]))
        end
      end
      nil
    end

    # The nodes of a def or a file, without those of the defs in it.
    # @rbs part: Prism::Node
    #: (Prism::Node) -> Array[Prism::Node]
    def self.inside(part)
      found = part.compact_child_nodes
      found.each { found.concat(_1.compact_child_nodes) unless _1.is_a?(Prism::DefNode) }
      found
    end

    # @rbs node: Prism::Node
    #: (Prism::Node) -> Array[Prism::Node]
    def self.all(node)
      found = [node] #: Array[Prism::Node]
      found.each { found.concat(_1.compact_child_nodes) }
      found
    end

    # The names a statement gives a class: a def of its object, those of a
    # `class << self`, of a concern's class_methods, and of a module named
    # ClassMethods, and a named scope.
    # @rbs node: Prism::Node
    #: (Prism::Node) -> Array[String]
    def self.on_the_class(node)
      case node
      when Prism::DefNode then node.receiver ? [node.name.to_s] : []
      when Prism::SingletonClassNode then defs(node)
      when Prism::ModuleNode then node.name == :ClassMethods ? defs(node) : []
      when Prism::CallNode
        first = node.arguments&.arguments&.first
        if node.name == :class_methods then defs(node)
        elsif node.name == :scope && first.is_a?(Prism::SymbolNode) then [first.unescaped]
        else []
        end
      else []
      end
    end

    # @rbs node: Prism::Node
    #: (Prism::Node) -> Array[String]
    def self.defs(node) = all(node).filter_map { _1.name.to_s if _1.is_a?(Prism::DefNode) }

    # @rbs grouped: Hash[String, Set[String]]
    # @rbs path: String
    # @rbs part: Prism::Node
    #: (Hash[String, Set[String]], String, Prism::Node) -> Set[String]
    def self.names_in(grouped, path, part) = grouped[path] | grouped["#{path}:#{part.location.start_offset}"]

    # Adds the names of a def or a file that hold a grouped value: a local
    # of the part, an instance variable of the file, and, for every file,
    # a method or a named scope whose body gives one.
    # @rbs grouped: Hash[String, Set[String]]
    # @rbs path: String
    # @rbs part: Prism::Node
    # @rbs nodes: Array[Prism::Node]
    #: (Hash[String, Set[String]], String, Prism::Node, Array[Prism::Node]) -> void
    def self.hold(grouped, path, part, nodes)
      names = names_in(grouped, path, part)
      methods = grouped["methods"]
      nodes.each do |node|
        case node
        when Prism::LocalVariableWriteNode, Prism::LocalVariableOrWriteNode
          grouped["#{path}:#{part.location.start_offset}"] << node.name.to_s if grouped?(node.value, names, methods)
        when Prism::InstanceVariableWriteNode, Prism::InstanceVariableOrWriteNode
          grouped[path] << node.name.to_s if grouped?(node.value, names, methods)
        when Prism::CallNode
          first, last = node.arguments&.arguments
          methods << first.unescaped if node.name == :scope && first.is_a?(Prism::SymbolNode) && last.is_a?(Prism::LambdaNode) && last.body && grouped?(last.body, names, methods)
        end
      end
      return unless part.is_a?(Prism::DefNode) && (body = part.body)

      ends = [body, *nodes.filter_map { _1.arguments if _1.is_a?(Prism::ReturnNode) }] #: Array[Prism::Node]
      methods << part.name.to_s if ends.any? { grouped?(_1, names, methods) }
    end

    # Whether the value may be a grouped relation. A branch may give any of
    # its ends, and a body its last statement.
    # @rbs node: Prism::Node?
    # @rbs names: Set[String]
    # @rbs methods: Set[String]
    #: (Prism::Node?, Set[String], Set[String]) -> bool
    def self.grouped?(node, names, methods)
      case node
      when Prism::LocalVariableReadNode, Prism::InstanceVariableReadNode then names.include?(node.name.to_s)
      when Prism::LocalVariableWriteNode, Prism::LocalVariableOrWriteNode, Prism::InstanceVariableWriteNode, Prism::InstanceVariableOrWriteNode then grouped?(node.value, names, methods)
      when Prism::StatementsNode then grouped?(node.body.last, names, methods)
      when Prism::ParenthesesNode then grouped?(node.body, names, methods)
      when Prism::CallNode
        name = node.name.to_s
        return true if GROUPS.include?(name) || methods.include?(name)

        KEEPS.include?(name) && (grouped?(node.receiver, names, methods) || (name == "merge" && grouped?(node.arguments&.arguments&.first, names, methods)))
      when Prism::IfNode, Prism::UnlessNode, Prism::ElseNode, Prism::CaseNode, Prism::WhenNode, Prism::BeginNode, Prism::RescueNode, Prism::OrNode, Prism::AndNode, Prism::ArgumentsNode
        node.compact_child_nodes.any? { grouped?(_1, names, methods) }
      else false
      end
    end
  end
end
