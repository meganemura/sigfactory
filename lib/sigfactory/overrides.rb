# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require "set"
require_relative "closed_world"
require_relative "outline"
require_relative "redefined"

module Sigfactory
  # The methods that a class below may answer with a body no namespace lists:
  # `Sub.class_eval { def title = 1 }`, `def Sub.title`, a def in the block of
  # `Class.new(Base)`, a def in a def. A call that the checker reads as
  # Base#title gets that body on such an object, so Base#title has no result
  # that holds for every call. Pure: texts and outlines in, the place of the
  # other body out. It knows Prism and nothing of Steep, Rails, or files; the
  # caller says which classes stand in one ancestry.
  #
  # A method that a namespace lists is not asked about here. The family of a
  # method (Signatures::Writer#own_methods) compares its body with the others.
  class Overrides
    # What a superclass is written as where it makes a new class of its own.
    MAKES = /\A(?:::)?(?:Struct\.new|Data\.define)\b/ #: Regexp

    # The classes and modules of the texts whose ancestry no text settles, by
    # name: each may stand below any class. In `class Sub < pick`, a call gives
    # the superclass, and in `Parent = Base` or `Sub = Class.new(Base)` a
    # constant does that is written with a value.
    attr_reader :loose #: Set[String]

    # @rbs @named: Hash[String, Array[Redefined::Definition]]
    # @rbs @open: Array[Redefined::Definition]

    # outlines are the namespaces of the texts, and settled the names of those
    # whose superclass the booted app gave.
    # @rbs texts: Hash[String, String]
    # @rbs outlines: Array[Outline::Namespace]
    # @rbs settled: Set[String]
    #: (Hash[String, String], Array[Outline::Namespace], Set[String]) -> void
    def initialize(texts, outlines, settled)
      @open, named = Redefined.definitions(texts).reject { _1.owners.nil? }.partition { _1.names.nil? || _1.names.any?(Regexp) }
      @named = {}
      named.each { |each| (each.names || []).each { |name| (@named[name.to_s] ||= []) << each } }
      written, any = values(texts)
      held = outlines.to_set { last(_1.name) }
      @loose = outlines.reject { settled.include?(_1.name) }.select { loose?(_1, written, any ? held : nil) }.to_set(&:name)
    end

    # The place of a definition of the name that may answer ahead of a listed
    # method, or nil. listed says whether a namespace lists the method of an
    # owner, and below whether an owner may stand in one ancestry with it.
    # @rbs name: String
    # @rbs singleton: bool
    # @rbs listed: ^(String) -> bool
    # @rbs below: ^(String) -> bool
    #: (String, bool, ^(String) -> bool, ^(String) -> bool) -> String?
    def place(name, singleton, listed, below)
      found = [*@named[name], *@open].find do |each|
        next unless each.singleton.nil? || each.singleton == singleton
        next unless each.names.nil? || ClosedWorld.gives?(each, name)

        (each.owners || []).any? { |owner| !listed.(owner) && below.(owner) }
      end
      found && "#{found.label} at #{found.path}:#{found.line}"
    end

    private

    # @rbs name: String
    #: (String) -> String
    def last(name) = name.split("::").last.to_s

    # Whether no text settles the superclass of a class. held is what the
    # texts define where one of them writes a constant that it does not name,
    # which may then be any that no text defines.
    # @rbs outline: Outline::Namespace
    # @rbs written: Set[String]
    # @rbs held: Set[String]?
    #: (Outline::Namespace, Set[String], Set[String]?) -> bool
    def loose?(outline, written, held)
      return true if outline.kind == "class" && written.include?(last(outline.name))

      parent = outline.superclass&.path
      return false if parent.nil? || parent.match?(MAKES) || parent.end_with?("]")
      return true unless parent.match?(/\A(?:::)?[A-Z]\w*(?:::[A-Z]\w*)*\z/)

      written.include?(last(parent)) || (!held.nil? && !held.include?(last(parent)))
    end

    # The last names of the constants that a text writes with a value other
    # than a literal, and whether a text writes one it does not name.
    # @rbs texts: Hash[String, String]
    #: (Hash[String, String]) -> [Set[String], bool]
    def values(texts)
      found = Set.new #: Set[String]
      any = false
      texts.each_value do |text|
        nodes = [Prism.parse(text).value] #: Array[Prism::Node]
        nodes.each do |node|
          nodes.concat(node.compact_child_nodes)
          case node
          when Prism::ConstantWriteNode, Prism::ConstantOrWriteNode, Prism::ConstantAndWriteNode then found << node.name.to_s if class?(node.value)
          when Prism::ConstantPathWriteNode, Prism::ConstantPathOrWriteNode, Prism::ConstantPathAndWriteNode then found << node.target.name.to_s if class?(node.value)
          when Prism::ConstantTargetNode, Prism::ConstantPathTargetNode then found << node.name.to_s
          when Prism::SymbolNode, Prism::StringNode then any = true if node.unescaped == "const_set"
          when Prism::CallNode
            next unless node.name == :const_set

            name = node.arguments&.arguments&.first
            name.is_a?(Prism::SymbolNode) || name.is_a?(Prism::StringNode) ? found << name.unescaped : any = true
          end
        end
      end
      [found, any]
    end

    # Whether a value may be a class with a superclass of the project's.
    # @rbs value: Prism::Node
    #: (Prism::Node) -> bool
    def class?(value)
      return false if value.slice.match?(MAKES)

      Redefined::Walk::LITERALS.none? { value.is_a?(_1) }
    end
  end
end
