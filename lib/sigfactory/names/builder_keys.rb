# frozen_string_literal: true
# rbs_inline: enabled

require "prism"

module Sigfactory
  # The keys that a text writes with Jbuilder, as `title` and `users` in
  # `json.title book.title` and `json.users(users) { |user| ... }`. Jbuilder
  # has no method of such a name: its method_missing takes every one for a
  # key, so no signature can list them in advance.
  #
  # It follows the builder by its name: `json`, and the parameter of a block
  # that a call on the builder, or on Jbuilder itself, gives it. A builder
  # under another name is missed, which leaves its keys undeclared and
  # changes no type.
  #
  # It is pure: a Ruby text in, the names out. It knows Prism and nothing of
  # Rails, Steep, or files.
  module BuilderKeys
    # What Jbuilder's handler, and every example of its own, names a builder.
    BUILDER = :json #: Symbol
    CLASSES = /\A(?:::)?Jbuilder(?:Template)?\z/ #: Regexp
    # `call` is Jbuilder's own. A name that BasicObject has, or that starts as the methods
    # Jbuilder keeps to itself do, is no key.
    KEY = /\A(?!(?:call|instance_eval|instance_exec|initialize|method_missing|singleton_method_\w+)\z)[a-z][a-z0-9_]*\z/ #: Regexp

    # @rbs text: String
    #: (String) -> Array[String]
    def self.of(text)
      return [] unless text.include?("json") || text.include?("Jbuilder")

      result = Prism.parse(text)
      return [] unless result.success?

      found = [] #: Array[String]
      read(result.value, [BUILDER], found)
      found.uniq.sort
    end

    # The name under which a contract asks for `handed`: no app writes a
    # method of it, since a template's `json` is a local.
    HANDED = "json=" #: String
    # A call that takes a template's locals beside its name.
    RENDERS = /render|partial/ #: Regexp

    # The line where a text may make a builder that answers a key its own
    # way, or nil. A class below Jbuilder may, so any use of the class
    # counts but a call on it and a class body that opens it: the booted app
    # shows what those change.
    # @rbs text: String
    #: (String) -> Integer?
    def self.other_builder(text)
      return unless text.match?(/\bjson\b|Jbuilder/)

      result = Prism.parse(text)
      return unless result.success?

      nodes = [result.value] #: Array[Prism::Node]
      while (node = nodes.pop)
        case node
        when Prism::CallNode, Prism::ClassNode
          plain = node.is_a?(Prism::CallNode) ? node.receiver : node.constant_path
          nodes.concat(node.compact_child_nodes.reject { _1.equal?(plain) && _1.slice.match?(CLASSES) })
          next
        when Prism::ConstantReadNode, Prism::ConstantPathNode, Prism::StringNode, Prism::SymbolNode
          return node.location.start_line if (node.is_a?(Prism::StringNode) || node.is_a?(Prism::SymbolNode) ? node.unescaped : node.slice).match?(CLASSES)
        end
        nodes.concat(node.compact_child_nodes)
      end
      handed(result.value)
    end

    # The line where a text gives a template a `json` that may be no builder
    # of its own: a Hash with that key, or `render "line", json: other`. A
    # `render json: book` names no template and is none. The template's own
    # `json` handed on is the builder, unless the text writes the local.
    # @rbs root: Prism::Node
    #: (Prism::Node) -> Integer?
    def self.handed(root)
      written = false
      nodes = [root] #: Array[Prism::Node]
      hashes = [] #: Array[Prism::HashNode | Prism::KeywordHashNode]
      while (node = nodes.pop)
        nodes.concat(node.compact_child_nodes)
        case node
        when Prism::LocalVariableWriteNode, Prism::LocalVariableTargetNode then written ||= node.name == BUILDER
        when Prism::HashNode then hashes << node
        when Prism::CallNode
          first, *others = node.arguments&.arguments
          named = first && !first.is_a?(Prism::KeywordHashNode) && node.name.to_s.match?(RENDERS)
          others&.each { hashes << _1 if _1.is_a?(Prism::KeywordHashNode) } if named
        end
      end
      hashes.each do |hash|
        hash.elements.each do |pair|
          next unless pair.is_a?(Prism::AssocNode)

          key = pair.key
          next unless (key.is_a?(Prism::SymbolNode) || key.is_a?(Prism::StringNode)) && key.unescaped == BUILDER.to_s

          value = pair.value #: Prism::Node
          value = value.value if value.is_a?(Prism::ImplicitNode)
          return pair.location.start_line if written || !builder?(value, [BUILDER])
        end
      end
      nil
    end

    # @rbs node: Prism::Node
    # @rbs builders: Array[Symbol]
    # @rbs found: Array[String]
    #: (Prism::Node, Array[Symbol], Array[String]) -> void
    def self.read(node, builders, found)
      if node.is_a?(Prism::CallNode) && (receiver = node.receiver)
        own = builder?(receiver, builders)
        found << node.name.to_s if own && node.name.match?(KEY)
        # The block of a call with a list gets the elements of the list.
        given = node.block if (own && node.arguments.nil?) || receiver.slice.match?(CLASSES)
        if given.is_a?(Prism::BlockNode) && (parameters = given.parameters).is_a?(Prism::BlockParametersNode)
          first = parameters.parameters&.requireds&.first
          builders += [first.name] if first.is_a?(Prism::RequiredParameterNode)
        end
      end
      node.compact_child_nodes.each { read(_1, builders, found) }
    end

    # @rbs node: Prism::Node
    # @rbs builders: Array[Symbol]
    #: (Prism::Node, Array[Symbol]) -> bool
    def self.builder?(node, builders)
      case node
      when Prism::LocalVariableReadNode then builders.include?(node.name)
      when Prism::CallNode then node.variable_call? && builders.include?(node.name)
      else false
      end
    end

    private_class_method :read, :builder?, :handed
  end
end
