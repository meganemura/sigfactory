# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require "set"
require_relative "../assigned"
require_relative "../diagnosis"
require_relative "../filtered_lists"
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
  # (Guarded). This is for what a note does not reach: a call on what a reader
  # gives, and a def of one line, whose reads `edits` writes as
  # `(@started||::Kernel.raise)` for the checker (LiteralShapes), since the
  # nil may be refused as an argument there too: `Time.now - @started`.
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

    # The reads of such variables in the defs that hold no note on them, by
    # path, each place as FilteredLists gives it. variables are the owner, the
    # name, and the type of each, and noted the lines of the notes by path and
    # name. One that may hold false is left as it is.
    # @rbs files: Hash[String, String]
    # @rbs variables: Array[[String, String, String]]
    # @rbs noted: Hash[[String, String], Array[Integer]]
    #: (Hash[String, String], Array[[String, String, String]], Hash[[String, String], Array[Integer]]) -> Hash[String, Array[FilteredLists::place]]
    def self.edits(files, variables, noted)
      return {} if variables.empty?

      code = Assigned::Code.new(files)
      found = {} #: Hash[String, Array[FilteredLists::place]]
      variables.each do |owner, name, type|
        next if type.match?(/\b(?:bool|false)\b/) || !code.classes.key?(owner)

        code.family(owner).each do |klass|
          code.classes.fetch(klass).defs.each_value do |one|
            lines = one.node.location.start_line..one.node.location.end_line
            next if noted.fetch([one.path, name], []).any? { lines.cover?(_1) }

            reads(one.node, name).each { |place| (found[one.path] ||= []) << FilteredLists.over(place, "(#{name}||::Kernel.raise)") }
          end
        end
      end
      found.transform_values(&:uniq)
    end

    # @rbs node: Prism::Node
    # @rbs name: String
    #: (Prism::Node, String) -> Array[Prism::Location]
    def self.reads(node, name)
      found = [] #: Array[Prism::Location]
      waiting = [node] #: Array[Prism::Node]
      while (one = waiting.shift)
        # `"#@name"` has no place for more than the name.
        next if one.is_a?(Prism::EmbeddedVariableNode) || one.is_a?(Prism::DefinedNode)

        found << one.location if one.is_a?(Prism::InstanceVariableReadNode) && one.name.to_s == name
        waiting.concat(one.compact_child_nodes)
      end
      found
    end
    private_class_method :reads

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
      place = TestNils.place(node) if node.is_a?(Prism::CallNode)
      [node, "::#{nesting.join("::")}"] if node.is_a?(Prism::CallNode) && place && place.start_line == diagnostic.line && place.start_character_column == diagnostic.column
    end
  end
end
