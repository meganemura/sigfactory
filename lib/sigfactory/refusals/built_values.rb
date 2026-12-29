# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require "set"
require_relative "../assigned"
require_relative "../diagnosis"
require_relative "../filtered_lists"
require_relative "../parameters"
require_relative "test_nils"
require_relative "../trees"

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
  # `edits` writes `(@started||::Kernel.raise)` in place of each such read, and
  # `reader_edits` `(errors||::Kernel.raise)` in place of a call that reaches
  # such readers alone, and the checker says what is left of its refusals
  # (LiteralShapes), an argument's too: `Time.now - @started`. Where another
  # nil of the same call shows only then, as the block of `@items.each(&)`,
  # `given?` says that this one asks for nothing (CLI#without_ruled_nils).
  #
  # `guarded` does the same for a def with no room that Guarded shows to start
  # with a value, as `def show = render(json: @order.note)` behind a callback
  # that finds the order.
  #
  # It is pure: the variables (Assigned.built), the readers, the checker's
  # calls, and a text or a diagnostic in, the places of the text and what to
  # write there, or whether the refused nil is one of these, out.
  # It knows Prism and nothing of Steep or files.
  class BuiltValues
    # @rbs @built: Set[[String, String]]
    # @rbs @readers: Hash[String, [String, String]]
    # @rbs @text: ^(String) -> String?
    # @rbs @trees: Hash[String, Prism::ProgramNode]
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

    # The reads in the defs that the notes of Guarded name by their first
    # lines. One that may hold false is left as it is.
    # @rbs text: String
    # @rbs notes: Array[Guarded::Note]
    #: (String, Array[Guarded::Note]) -> Array[FilteredLists::place]
    def self.guarded(text, notes)
      by_line = notes.reject { _1.type.match?(/\b(?:bool|false)\b/) }.group_by(&:line)
      found = [] #: Array[FilteredLists::place]
      waiting = [Trees.parse(text).value] #: Array[Prism::Node]
      while (one = waiting.shift)
        waiting.concat(one.compact_child_nodes)
        next unless one.is_a?(Prism::DefNode)

        by_line.fetch(one.location.start_line, []).map(&:name).uniq.each do |name|
          reads(one, name).each { |place| found << FilteredLists.over(place, "(#{name}||::Kernel.raise)") }
        end
      end
      found.uniq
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

      program = @trees[diagnostic.path] ||= Trees.parse(@text.call(diagnostic.path) || "").value
      call, owner = refused(program, diagnostic, [])
      case (value = call&.receiver)
      when Prism::InstanceVariableReadNode then @built.include?([owner.to_s, value.name.to_s])
      when Prism::CallNode then reader?(value, diagnostic.path)
      when Prism::LocalVariableReadNode then held?(program, value, diagnostic.path)
      else false
      end
    end

    # The calls of a reader of such a variable. Each place is as FilteredLists
    # gives it.
    # @rbs path: String
    # @rbs text: String
    #: (String, String) -> Array[FilteredLists::place]
    def reader_edits(path, text)
      return [] if @built.empty?

      found = [] #: Array[FilteredLists::place]
      calls_in(Trees.parse(text).value, path) { |place| found.push(FilteredLists.front(place, "("), FilteredLists.behind(place, "||::Kernel.raise)")) }
      found
    end

    private

    # Whether the def around a read of a local writes it from such readers
    # alone, as `customer = current_customer` does.
    # @rbs program: Prism::Node
    # @rbs read: Prism::LocalVariableReadNode
    # @rbs path: String
    #: (Prism::Node, Prism::LocalVariableReadNode, String) -> bool
    def held?(program, read, path)
      nodes = [program] #: Array[Prism::Node]
      nodes.each { |one| nodes.concat(one.compact_child_nodes.select { _1.location.start_offset <= read.location.start_offset && read.location.end_offset <= _1.location.end_offset }) }
      around = nodes.reverse.find { _1.is_a?(Prism::DefNode) } or return false
      inside = [around] #: Array[Prism::Node]
      inside.each { inside.concat(_1.compact_child_nodes) }
      named = inside.select { !_1.is_a?(Prism::LocalVariableReadNode) && _1.respond_to?(:name) && _1.name == read.name && !_1.is_a?(Prism::CallNode) } # steep:ignore NoMethod
      named.any? && named.all? { |one| one.is_a?(Prism::LocalVariableWriteNode) && (value = one.value).is_a?(Prism::CallNode) && reader?(value, path) }
    end

    # @rbs node: Prism::Node
    # @rbs path: String
    # @rbs &block: (Prism::Location) -> void
    #: (Prism::Node, String) { (Prism::Location) -> void } -> void
    def calls_in(node, path, &block)
      # `{ errors: }` has no place for brackets.
      return if node.is_a?(Prism::ImplicitNode)

      yield node.location if node.is_a?(Prism::CallNode) && reader?(node, path)
      node.compact_child_nodes.each { calls_in(_1, path, &block) }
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
