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

    private_class_method :read, :builder?
  end
end
