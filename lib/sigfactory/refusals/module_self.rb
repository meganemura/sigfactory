# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require_relative "../diagnosis"
require_relative "../checker/implements"
require_relative "../trees"

module Sigfactory
  # What self is in the defs of a module that classes with nothing in common
  # hold, or that a class extends itself with:
  #
  #     module FoundByNumber
  #       def numbered(number) = where(number: number)
  #     end
  #
  #     class Order < ApplicationRecord
  #       extend FoundByNumber
  #     end
  #
  # RBS gives a module a class as its self and no class's own object, and a
  # channel and a controller share no class but Object. So the checker reads
  # the module alone and refuses `where`.
  #
  # The note says that self is one of the holders. The checker answers a call
  # on a union only where each of them answers it, so a name that one holder
  # does not answer stays refused. It stands on the line of the module, where
  # it holds for each def in it, also one written with `=`.
  #
  # It is pure: a text and the type for each module in, the notes out. It
  # knows Prism and nothing of Steep, files, or Rails.
  module ModuleSelf
    REFUSED = /\AType `\(.*& ::([\w:]+)\)` does not have method `([^`]+)`/ #: Regexp

    # The module whose own self a refusal names, nil for any other.
    # @rbs diagnostic: Diagnostic
    #: (Diagnostic) -> String?
    def self.refused(diagnostic) = REFUSED.match(diagnostic.message)&.[](1)

    # The refusals that the checker takes back once it reads the module on
    # each class that holds it.
    # @rbs before: Array[Diagnostic]
    # @rbs after: Array[Diagnostic]
    #: (Array[Diagnostic], Array[Diagnostic]) -> Array[Diagnostic]
    def self.gone(before, after)
      left = after.to_set { [_1.line, name(_1)] }
      before.reject { left.include?([_1.line, name(_1)]) }
    end

    # The method that a refusal names, whatever type it names with it.
    # @rbs diagnostic: Diagnostic
    #: (Diagnostic) -> String
    def self.name(diagnostic) = diagnostic.message[/does not have method `([^`]+)`/, 1] || diagnostic.message
    private_class_method :name

    # The lines of the text that open one of the modules, each with the type
    # of an instance of it.
    # @rbs text: String
    # @rbs types: Hash[String, String]
    #: (String, Hash[String, String]) -> Hash[Integer, String]
    def self.notes(text, types)
      return {} unless types.each_key.any? { |name| text.match?(/\bmodule\s+(?:::)?(?:\w+::)*#{name.split("::").last}\b/) }

      found = {} #: Hash[Integer, String]
      walk(Trees.parse(text).value, [], types, found)
      found
    end

    # @rbs node: Prism::Node
    # @rbs nesting: Array[String]
    # @rbs types: Hash[String, String]
    # @rbs found: Hash[Integer, String]
    #: (Prism::Node, Array[String], Hash[String, String], Hash[Integer, String]) -> void
    def self.walk(node, nesting, types, found)
      if node.is_a?(Prism::ModuleNode) || node.is_a?(Prism::ClassNode)
        path = Implements.path(node.constant_path) or return
        inner = node.constant_path.slice.start_with?("::") ? [path] : [*nesting, path]
        type = types[inner.join("::")]
        place = node.constant_path.location
        # A note on a line with more than the name could end up in a def, or
        # behind a comment that says something else to the checker.
        plain = place.slice_lines.byteslice(place.end_column..).to_s.strip.empty?
        found[place.end_line] = type if type && plain && node.is_a?(Prism::ModuleNode)
        nesting = inner
      end
      node.compact_child_nodes.each { walk(_1, nesting, types, found) }
    end
    private_class_method :walk
  end
end
