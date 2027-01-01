# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require_relative "../filtered_lists"
require_relative "../trees"

module Sigfactory
  # In the body of `module Customer::Robot`, `Robot::CallJob` is the CallJob
  # of `::Robot`: Ruby looks for Robot inside Customer::Robot, and then at the
  # top, since the body never opens Customer. The checker takes the module for
  # its own last name, and says that it has no CallJob.
  #
  # It takes `Robot` alone for the module as well, so `Robot.start` in the body
  # of `module Customer::Robot` is refused for a method of `::Robot`. `edits`
  # writes `::Robot` there, and the checker says what is left (LiteralShapes):
  # a method that `::Robot` has not stays refused.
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

    # What gives a body constants that it does not show.
    MIXERS = %i[include prepend].freeze #: Array[Symbol]

    # The places where a module with a compact name, at the top of the file,
    # reads its own last name alone, each as FilteredLists gives it. A body that
    # may hold a constant of the name says nothing: one that writes it, opens a
    # class or a module of it, or mixes a module in. The block says whether the
    # module has such a constant from elsewhere.
    # @rbs program: Prism::ProgramNode
    # @rbs &held: (String, String) -> bool
    #: (Prism::ProgramNode) { (String, String) -> bool } -> Array[FilteredLists::place]
    def self.edits(program)
      places = [] #: Array[FilteredLists::place]
      program.statements.body.each do |node|
        path = node.constant_path if node.is_a?(Prism::ModuleNode)
        body = node.body if node.is_a?(Prism::ModuleNode)
        next unless body && path.is_a?(Prism::ConstantPathNode) && path.parent && (name = path.name) && !yield(path.slice.delete_prefix("::"), name.to_s)

        reads = [] #: Array[Prism::ConstantReadNode]
        places.concat(reads.map { FilteredLists.over(_1.location, "::#{name}") }) if read_alone(body, name, reads)
      end
      places
    end

    # Gathers the reads of the name alone, and says whether nothing in the body
    # may give the module a constant of it. A class or a module inside has
    # constants of its own, so what it reads is left out.
    # @rbs node: Prism::Node
    # @rbs name: Symbol
    # @rbs reads: Array[Prism::ConstantReadNode]
    #: (Prism::Node, Symbol, Array[Prism::ConstantReadNode]) -> bool
    def self.read_alone(node, name, reads)
      case node
      when Prism::ConstantReadNode
        reads << node if node.name == name
        return true
      when Prism::ClassNode, Prism::ModuleNode then return node.constant_path.slice != name.to_s
      when Prism::ConstantWriteNode, Prism::ConstantOrWriteNode, Prism::ConstantAndWriteNode, Prism::ConstantOperatorWriteNode, Prism::ConstantTargetNode
        return false if node.name == name
      when Prism::CallNode then return false if MIXERS.include?(node.name) || node.name == :const_set
      end
      node.compact_child_nodes.map { read_alone(_1, name, reads) }.all?
    end
    private_class_method :read_alone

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
