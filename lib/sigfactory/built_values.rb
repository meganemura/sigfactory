# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require "set"
require_relative "filtered_lists"
require_relative "parameters"

module Sigfactory
  # The reads of a value that `initialize` wrote:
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
  # (Guarded). A def of one line has none, and neither has a call of a reader.
  # `edits` writes `(errors||::Kernel.raise)` in place of each such read, and
  # the checker says what is left of its refusals (LiteralShapes).
  #
  # It is pure: the variables (Assigned.built), the readers, the checker's
  # calls, and a text in, the places of the text and what to write there out.
  # It knows Prism and nothing of Steep or files.
  class BuiltValues
    # @rbs @built: Set[[String, String]]
    # @rbs @readers: Hash[String, [String, String]]
    # @rbs @calls: Hash[[String, Integer, String], Array[Parameters::Call]]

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
    #: (Set[[String, String]], Hash[String, [String, String]], Array[Parameters::Call]) -> void
    def initialize(built, readers, calls)
      @built = built
      @readers = readers
      @calls = calls.group_by { [_1.path, _1.line, _1.name] }
    end

    # Each place is as FilteredLists gives it.
    # @rbs path: String
    # @rbs text: String
    #: (String, String) -> Array[FilteredLists::place]
    def edits(path, text)
      return [] if @built.empty?

      found = [] #: Array[FilteredLists::place]
      reads(Prism.parse(text).value, path, []) { |place| found.push(FilteredLists.front(place, "("), FilteredLists.behind(place, "||::Kernel.raise)")) }
      found
    end

    private

    # @rbs node: Prism::Node
    # @rbs path: String
    # @rbs nesting: Array[String]
    # @rbs &block: (Prism::Location) -> void
    #: (Prism::Node, String, Array[String]) { (Prism::Location) -> void } -> void
    def reads(node, path, nesting, &block)
      case node
      when Prism::ClassNode, Prism::ModuleNode then nesting += [node.constant_path.slice.delete_prefix("::")]
      # Neither `{ errors: }` nor `"#@name"` has a place for brackets.
      when Prism::ImplicitNode, Prism::EmbeddedVariableNode then return
      when Prism::InstanceVariableReadNode then yield node.location if @built.include?(["::#{nesting.join("::")}", node.name.to_s])
      when Prism::CallNode then yield node.location if reader?(node, path)
      end
      node.compact_child_nodes.each { reads(_1, path, nesting, &block) }
    end

    # Whether the call reaches readers of such variables alone.
    # @rbs call: Prism::CallNode
    # @rbs path: String
    #: (Prism::CallNode, String) -> bool
    def reader?(call, path)
      return false if call.safe_navigation? || call.arguments || call.block

      reached = @calls.fetch([path, (call.message_loc || call.location).start_line, call.name.to_s], []).flat_map(&:reached)
      reached.any? && reached.all? { |name| (variable = @readers[name]) && @built.include?(variable) }
    end
  end
end
