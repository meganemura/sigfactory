# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require_relative "../trees"

module Sigfactory
  # In the body of `module Customer::Robot`, `Robot::CallJob` is the CallJob
  # of `::Robot`: Ruby looks for Robot inside Customer::Robot, and then at the
  # top, since the body never opens Customer. The checker takes the module for
  # its own last name, and says that it has no CallJob.
  #
  # Which constant Ruby finds there is the booted app's to say (`asked`, and
  # `Reflect.at_the_top`): one that is nearer may be private, or stand in a
  # module with no name, and the facts list neither. A body that the app did
  # not load has no answer, and the refusal stays.
  #
  # It is pure: a diagnostic, a text, and the facts in. It knows Prism and
  # nothing of Steep or files.
  module CompactNames
    # What stands between the name and each body around it, innermost first, in
    # what the app is asked.
    IN = " in " #: String

    OPENED = /^\s*(?:class|module)\s+(?:::)?\w+::/ #: Regexp

    # @rbs diagnostic: Diagnostic
    # @rbs facts: Facts
    #: (Diagnostic, Facts) { (String) -> String? } -> bool
    def self.top?(diagnostic, facts)
      return false unless diagnostic.id == "Ruby::UnknownConstant"

      text = yield diagnostic.path
      misread(text || "") do |path, question|
        last = path.name_loc
        return !facts.required_constants.fetch(question, []).empty? if [last.start_line, last.start_character_column] == [diagnostic.line, diagnostic.column]
      end
      false
    end

    # What the booted app is to say of a text: `Robot::CallJob in
    # Customer::Robot` for each such name.
    # @rbs text: String
    #: (String) -> Array[String]
    def self.asked(text)
      found = [] #: Array[String]
      misread(text) { |_, question| found << question }
      found.uniq
    end

    # Each name in a body whose own last name is its first one, with the
    # question.
    # @rbs text: String
    # @rbs &block: (Prism::ConstantPathNode, String) -> void
    #: (String) { (Prism::ConstantPathNode, String) -> void } -> void
    def self.misread(text, &block)
      return unless text.match?(OPENED)

      paths(Trees.parse(text).value, []) do |path, nesting|
        body = nesting.last
        yield path, [path.slice, *nesting.reverse].join(IN) if body && body.include?("::") && body.end_with?("::#{path.slice[/\A\w+/]}")
      end
    end

    # Each constant written as a path of plain names, with the classes and
    # modules whose bodies are around it, outermost first.
    # @rbs node: Prism::Node
    # @rbs nesting: Array[String]
    # @rbs &block: (Prism::ConstantPathNode, Array[String]) -> void
    #: (Prism::Node, Array[String]) { (Prism::ConstantPathNode, Array[String]) -> void } -> void
    def self.paths(node, nesting, &block)
      case node
      when Prism::ConstantPathNode
        yield node, nesting if node.slice.match?(/\A[A-Z]\w*(?:::[A-Z]\w*)+\z/)
      when Prism::ClassNode, Prism::ModuleNode
        name = node.constant_path.slice
        inside = name.start_with?("::") ? name.delete_prefix("::") : [nesting.last, name].compact.join("::")
        [node.constant_path, (node.superclass if node.is_a?(Prism::ClassNode))].compact.each { paths(_1, nesting, &block) }
        return node.body&.then { paths(_1, [*nesting, inside], &block) }
      when Prism::SingletonClassNode
        # The singleton class is asked first, and may hold any constant.
        return
      end
      node.compact_child_nodes.each { paths(_1, nesting, &block) }
    end
  end
end
