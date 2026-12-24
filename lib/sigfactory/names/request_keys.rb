# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require_relative "../literal"

module Sigfactory
  # Tells `params[:include]` in a controller, which reads what the request
  # sent under that key, from `HOW[:include]`, which may be a proc that takes
  # the name and mixes a module in. A text of the app that gives a controller
  # another `params` in plain sight leaves every such read as it is. That none
  # does so under a hidden name is what the types of the values that Rails
  # holds stand on too.
  #
  # Only a read right in a def of a class that is a controller by its name and
  # its superclass counts: a block may run on another object, and so may the
  # def of a module.
  #
  # It is pure: the app's texts in, the reads of a tree out. It knows Prism
  # and nothing of Steep or files.
  class RequestKeys
    CONTROLLER = /Controller\z/ #: Regexp
    ABOVE = /(?:Controller|\bActionController::(?:Base|API))\z/ #: Regexp
    # The last names of what a controller may come from besides.
    ROOTS = /\A(?:Base|API|Metal|Object|BasicObject|Kernel|Module|Class)\z/ #: Regexp

    # A text that writes the params of a controller or the variable behind
    # them, or changes the class of what they are.
    OTHER = /\.\s*params\s*(?:=(?![=~>])|\|\|=|&&=)|\bself\.params\s*,|\bparams=["'\s,)\]]|@_params\b|\bParameters\b[\w:]*\s*\.\s*(?!new\b|permit)[a-z]|\bclass\s+(?:<<\s*)?[\w:]*\bParameters\b/ #: Regexp
    WORD = /\bparams\b/ #: Regexp

    # The calls that make a method of a name they take, or run code in a
    # string.
    MAKES = %i[attr attr_reader attr_accessor attr_internal attr_internal_reader attr_internal_accessor mattr_reader mattr_accessor cattr_reader cattr_accessor class_attribute thread_mattr_accessor
               define_method define_singleton_method alias_method delegate def_delegator def_delegators def_instance_delegator def_instance_delegators instance_delegate alias_attribute attribute
               memoize send public_send __send__ class_eval module_eval instance_eval eval].to_set.freeze #: Set[Symbol]

    # The same in a text that no one parses, such as a template of Slim, whose
    # lines read `params` far more often than they define it. A list of names
    # may go on after a comma.
    WRITTEN = /\bdef\s+[\w.:]*\bparams\b|\b(?:alias|#{MAKES.map(&:to_s).join("|")})\b(?:[^\n]|,\s*\n)*\bparams\b|\bclass\s+\w*Controller\b/ #: Regexp

    # The calls whose block is the body of an example group, a class that no
    # controller comes from.
    GROUPS = %i[describe context feature shared_examples shared_examples_for shared_context].freeze #: Array[Symbol]

    # @rbs @texts: Hash[String, String]
    # @rbs @own: bool?

    # @rbs texts: Hash[String, String]
    #: (Hash[String, String]) -> void
    def initialize(texts)
      @texts = texts
    end

    # The reads of a tree that take a key of the request.
    # @rbs tree: Prism::Node
    #: (Prism::Node) -> Set[Prism::Node]
    def reads(tree)
      found = Set.new.compare_by_identity #: Set[Prism::Node]
      nodes = [[tree, false, false]] #: Array[[Prism::Node, bool, bool]]
      nodes.each do |node, controller, inside|
        case node
        when Prism::ClassNode then controller, inside = controller?(node), false
        when Prism::ModuleNode, Prism::SingletonClassNode, Prism::BlockNode, Prism::LambdaNode then controller = false
        when Prism::DefNode then controller, inside = controller && node.receiver.nil? && !inside, true
        when Prism::CallNode then found << node if controller && inside && read?(node)
        end
        node.compact_child_nodes.each { nodes << [_1, controller, inside] }
      end
      found.empty? || own? ? Set.new.compare_by_identity : found
    end

    private

    # @rbs node: Prism::CallNode
    #: (Prism::CallNode) -> bool
    def read?(node)
      from = node.receiver
      given = node.arguments&.arguments || [] #: Array[Prism::Node]
      node.name == :[] && node.block.nil? && given.size == 1 && (given.first.is_a?(Prism::SymbolNode) || given.first.is_a?(Prism::StringNode)) &&
        from.is_a?(Prism::CallNode) && from.name == :params && from.receiver.nil? && from.arguments.nil? && from.block.nil?
    end

    # @rbs node: Prism::ClassNode
    #: (Prism::ClassNode) -> bool
    def controller?(node) = node.name.to_s.match?(CONTROLLER) && node.superclass&.slice.to_s.match?(ABOVE)

    # Whether a text gives a controller a `params` of its own.
    #: () -> bool
    def own?
      own = @own
      own = @own = @texts.any? { |path, text| !text.valid_encoding? || text.match?(OTHER) || (text.match?(/#{WORD}|#{CONTROLLER.source.delete_suffix("\\z")}\b/) && gives?(path, text)) } if own.nil?
      own
    end

    # A class that is no controller, and that none comes from, has a `params`
    # of its own (apart).
    # @rbs path: String
    # @rbs text: String
    #: (String, String) -> bool
    def gives?(path, text)
      trees = Elsewhere.trees(path, text)
      return text.match?(WRITTEN) if trees.empty?

      nodes = trees.map { [_1, false] } #: Array[[Prism::Node, bool]]
      nodes.each do |node, apart|
        case node
        when Prism::ClassNode
          name = node.name.to_s
          above = node.superclass&.slice.to_s[/\w*\z/].to_s
          return true if name.match?(CONTROLLER) && !above.empty? && !above.match?(CONTROLLER) && !above.match?(ROOTS)

          apart = !name.match?(CONTROLLER) && !name.match?(ROOTS)
        when Prism::ModuleNode, Prism::SingletonClassNode, Prism::LambdaNode then apart = false
        when Prism::DefNode then return true if !apart && node.name == :params
        when Prism::AliasMethodNode then return true if !apart && node.new_name.slice.match?(WORD)
        when Prism::CallNode
          return true if !apart && MAKES.include?(node.name) && spells?(node.arguments)

          apart = GROUPS.include?(node.name) if node.block
        end
        node.compact_child_nodes.each { nodes << [_1, apart] }
      end
      false
    end

    # Whether a value holds the name, or code that does.
    # @rbs node: Prism::Node?
    #: (Prism::Node?) -> bool
    def spells?(node)
      nodes = [node].compact #: Array[Prism::Node]
      nodes.any? do |each|
        nodes.concat(each.compact_child_nodes) unless each.is_a?(Prism::KeywordHashNode)
        (each.is_a?(Prism::SymbolNode) || each.is_a?(Prism::StringNode)) && each.unescaped.match?(WORD)
      end
    end
  end
end

# Below, since each of them reads the ones above it.
require_relative "../closed_world"
require_relative "elsewhere"
