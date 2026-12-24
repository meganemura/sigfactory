# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require "set"
require_relative "../closed_world"
require_relative "../literal"
require_relative "elsewhere"

module Sigfactory
  # Whether some text may run a macro of a module on a class that no text and
  # no booted app shows to have it:
  #
  #     Shelf.method(:priced).unbind.bind_call(Crate, name)
  #     Crate.class_eval("include Priced; priced :total")
  #
  # A send in the methods that a macro makes counts for the classes that have
  # the macro (Parameters, UnsharedObjects). With such a text it counts for
  # every class.
  #
  # It is pure: texts in, an answer out. It knows Prism and nothing of Steep or
  # files.
  module CarriedMacros
    BINDS = %i[bind bind_call].to_set.freeze #: Set[Symbol]
    HINT = /\bbind(?:_call)?\b|_eval\b|\beval\b|_exec\b/ #: Regexp

    # What gives an object the methods of a module, in a string of code.
    MIXES = /\b(?:include|extend|prepend|append_features|extend_object|prepend_features)\b/ #: Regexp

    # Every text of the app counts, checked or not.
    # @rbs texts: Hash[String, String]
    #: (Hash[String, String]) -> bool
    def self.any?(texts)
      texts.any? do |path, text|
        text = text.scrub unless text.valid_encoding?
        text.match?(HINT) && Elsewhere.trees(path, text).any? { in_tree?(_1) }
      end
    end

    # Whether a tree binds a method object to another one, or names a method
    # that does, or runs a string that holds a mixin.
    # @rbs tree: Prism::Node
    #: (Prism::Node) -> bool
    def self.in_tree?(tree)
      evaluates = false
      mixes = false
      nodes = [tree] #: Array[Prism::Node]
      nodes.each do |node|
        case node
        when Prism::CallNode
          return true if BINDS.include?(node.name) && !apart?(node)

          evaluates ||= ClosedWorld::STRING_EVALS.include?(node.name) && !node.arguments.nil?
        when Prism::SymbolNode then return true if BINDS.include?(Literal.symbol(node.unescaped))
        when Prism::StringNode then mixes ||= node.unescaped.scrub.match?(MIXES)
        end
        nodes.concat(node.compact_child_nodes)
      end
      evaluates && mixes
    end
    private_class_method :in_tree?

    # Whether a bind is one of another object, such as a socket's, which takes
    # a text or a number. Neither of those is a class.
    # @rbs call: Prism::CallNode
    #: (Prism::CallNode) -> bool
    def self.apart?(call)
      return true if call.receiver.nil?

      first = call.arguments&.arguments&.first
      first.is_a?(Prism::StringNode) || first.is_a?(Prism::InterpolatedStringNode) || first.is_a?(Prism::IntegerNode)
    end
    private_class_method :apart?
  end
end
