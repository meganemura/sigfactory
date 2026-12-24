# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require "set"
require_relative "../diagnosis"
require_relative "../parameters"
require_relative "test_nils"

module Sigfactory
  # The refusals of a nil on a value that `initialize` wrote:
  #
  #     def initialize(text)
  #       @text = text
  #       @errors = []
  #     end
  #
  #     def errors = @errors
  #     def valid? = errors.empty?
  #
  # A program that loads objects from data, or calls methods by names it
  # computes, may make one that never ran `initialize`, so the type of
  # `@errors` holds a nil: a type is true of every object. The line asks for
  # nothing, though, since each object that `new` made has the list.
  #
  # A read of the variable itself gets a note where the def has room for one
  # (Guarded). This is for the calls that a note does not reach: on what a reader
  # gives, and in a def of one line.
  #
  # It is pure: the variables (Assigned.built), the readers, the checker's
  # calls, a text, and a diagnostic in. It knows Prism and nothing of Steep
  # or files.
  class BuiltValues
    # @rbs @built: Set[[String, String]]
    # @rbs @readers: Hash[String, [String, String]]
    # @rbs @calls: Hash[[String, Integer, String], Array[Parameters::Call]]
    # @rbs @text: ^(String) -> String?
    # @rbs @trees: Hash[String, Prism::Node]

    # The variable that a def with no parameter gives, where its body is
    # that read alone.
    # @rbs node: Prism::DefNode
    #: (Prism::DefNode) -> String?
    def self.read_in(node)
      body = node.body
      only = body.body.first if body.is_a?(Prism::StatementsNode) && body.body.size == 1
      only.name.to_s if only.is_a?(Prism::InstanceVariableReadNode) && node.parameters.nil?
    end

    # built holds the variables, by owner and name, and readers the methods
    # that give a variable, by the name the checker gives each.
    # @rbs built: Set[[String, String]]
    # @rbs readers: Hash[String, [String, String]]
    # @rbs calls: Array[Parameters::Call]
    # @rbs &text: (String) -> String?
    #: (Set[[String, String]], Hash[String, [String, String]], Array[Parameters::Call]) { (String) -> String? } -> void
    def initialize(built, readers, calls, &text)
      @built = built
      @readers = readers
      @calls = calls.group_by { [_1.path, _1.line, _1.name] }
      @text = text
      @trees = {}
    end

    # Whether the diagnostic refuses a call for a nil on such a value.
    # @rbs diagnostic: Diagnostic
    #: (Diagnostic) -> bool
    def given?(diagnostic)
      return false if @built.empty? || !TestNils.nil?(diagnostic)

      program = @trees[diagnostic.path] ||= Prism.parse(@text.call(diagnostic.path) || "").value
      call, owner = refused(program, diagnostic, [])
      case (value = call&.receiver)
      when Prism::InstanceVariableReadNode then @built.include?([owner.to_s, value.name.to_s])
      when Prism::CallNode
        return false if value.safe_navigation? || value.arguments || value.block

        reached = @calls.fetch([diagnostic.path, (value.message_loc || value.location).start_line, value.name.to_s], []).flat_map(&:reached)
        reached.any? && reached.all? { |name| (variable = @readers[name]) && @built.include?(variable) }
      else false
      end
    end

    private

    # The refused call, and the class that its def is written in.
    # @rbs node: Prism::Node
    # @rbs diagnostic: Diagnostic
    # @rbs nesting: Array[String]
    #: (Prism::Node, Diagnostic, Array[String]) -> [Prism::CallNode, String]?
    def refused(node, diagnostic, nesting)
      return unless diagnostic.line.between?(node.location.start_line, node.location.end_line)

      nesting += [node.constant_path.slice.delete_prefix("::")] if node.is_a?(Prism::ClassNode) || node.is_a?(Prism::ModuleNode)
      node.compact_child_nodes.each do |child|
        found = refused(child, diagnostic, nesting)
        return found if found
      end
      place = node.message_loc if node.is_a?(Prism::CallNode)
      [node, "::#{nesting.join("::")}"] if node.is_a?(Prism::CallNode) && place && place.start_line == diagnostic.line && place.start_character_column == diagnostic.column
    end
  end
end
