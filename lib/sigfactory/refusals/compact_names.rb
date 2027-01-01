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

    # The calls in the body of a module that give it no constant, each with
    # names or defs alone.
    QUIET = %i[private public protected module_function private_class_method public_class_method attr_reader attr_writer attr_accessor private_constant].freeze #: Array[Symbol]

    # What may give a module a constant from a def, or from a value.
    CHANGERS = %i[
      include prepend extend const_set autoload eval instance_eval class_eval module_eval instance_exec class_exec module_exec send __send__ public_send method public_method
    ].freeze #: Array[Symbol]

    # The nodes that open a body or write a constant.
    WRITES = [
      Prism::SingletonClassNode, Prism::ClassNode, Prism::ModuleNode,
      Prism::ConstantWriteNode, Prism::ConstantOrWriteNode, Prism::ConstantAndWriteNode, Prism::ConstantOperatorWriteNode, Prism::ConstantTargetNode,
      Prism::ConstantPathWriteNode, Prism::ConstantPathOrWriteNode, Prism::ConstantPathAndWriteNode, Prism::ConstantPathOperatorWriteNode, Prism::ConstantPathTargetNode
    ].freeze #: Array[singleton(Prism::Node)]

    # Code of any text that may put a constant into a module `Robot` from
    # outside its body.
    # @rbs name: String
    #: (String) -> Regexp
    def self.from_outside(name) = /(?<!\w)#{name}::#{name}(?!\w)|(?<!\w)#{name}\s*(?:&\.|\.|::)\s*(?:#{Regexp.union(CHANGERS.map(&:to_s)).source})(?!\w)/

    # A second body may write even a private constant, including from a
    # block that the app has not run. Count nested openings as well.
    # @rbs texts: Array[String]
    # @rbs name: String
    #: (Array[String], String) -> bool
    def self.reopened?(texts, name)
      return true if texts.any?(from_outside(name))

      texts.select { _1.include?(name) || _1.match?(MUTATION) }.sum { openings(Trees.parse(_1).value, name) } != 1
    end

    MUTATION = /\b(?:include|prepend|extend|const_set|autoload|class_eval|module_eval|instance_eval|class_exec|module_exec|instance_exec)\b/ #: Regexp

    # Count an uncertain write as two bodies. A receiver such as a local
    # variable may hold the module even in a file that never names it.
    # @rbs node: Prism::Node
    # @rbs name: String
    #: (Prism::Node, String) -> Integer
    def self.openings(node, name)
      count = 0
      case node
      when Prism::ClassNode, Prism::ModuleNode
        count = 1 if node.constant_path.slice.split("::").last.to_s.strip == name
      when Prism::ConstantWriteNode, Prism::ConstantOrWriteNode, Prism::ConstantAndWriteNode, Prism::ConstantOperatorWriteNode, Prism::ConstantTargetNode, Prism::ConstantPathTargetNode
        return 2 if node.name.to_s == name
      when Prism::ConstantPathWriteNode, Prism::ConstantPathOrWriteNode, Prism::ConstantPathAndWriteNode, Prism::ConstantPathOperatorWriteNode
        return 2 if node.target.name.to_s == name
      when Prism::CallNode
        return 2 if writer?(node, name)
      end
      node.compact_child_nodes.sum { openings(_1, name) } + count
    end
    private_class_method :openings

    # @rbs call: Prism::CallNode
    # @rbs name: String
    #: (Prism::CallNode, String) -> bool
    def self.writer?(call, name)
      first = call.arguments&.arguments&.first
      case call.name
      when :autoload, :const_set
        return true unless first.is_a?(Prism::StringNode) || first.is_a?(Prism::SymbolNode)

        first.unescaped == name
      when :include, :prepend, :extend
        !call.receiver.nil?
      when :class_eval, :module_eval, :instance_eval, :class_exec, :module_exec, :instance_exec
        receiver = call.receiver
        return true unless receiver.is_a?(Prism::ConstantReadNode) || receiver.is_a?(Prism::ConstantPathNode)

        receiver.name.to_s == name
      when :send, :public_send, :__send__, :method, :public_method
        (first.is_a?(Prism::StringNode) || first.is_a?(Prism::SymbolNode)) && CHANGERS.include?(first.unescaped.to_sym)
      else false
      end
    end
    private_class_method :writer?

    # The places where a module with a compact name, at the top of the file,
    # reads its own last name alone, each as FilteredLists gives it. Only a body
    # whose every statement is known to give the module no constant of the name
    # counts, and the block says whether it has one from elsewhere.
    # @rbs program: Prism::ProgramNode
    # @rbs &held: (String, String) -> bool
    #: (Prism::ProgramNode) { (String, String) -> bool } -> Array[FilteredLists::place]
    def self.edits(program)
      places = [] #: Array[FilteredLists::place]
      program.statements.body.each do |node|
        next unless node.is_a?(Prism::ModuleNode)

        path = node.constant_path
        next unless path.is_a?(Prism::ConstantPathNode) && path.parent && (name = path.name) && plain?(node.body, name)

        reads = [] #: Array[Prism::ConstantReadNode]
        read_alone(node.body, name, reads)
        places.concat(reads.map { FilteredLists.over(_1.location, "::#{name}") }) if reads.any? && !yield(path.slice.delete_prefix("::"), name.to_s)
      end
      places
    end

    # Whether each statement of the body gives it no constant of the name: a
    # def, another constant, `class << self` with such a body, `extend self`, and
    # the calls of QUIET. A module that the body extends itself with would bring
    # its constants to `class << self`.
    # @rbs body: Prism::Node?
    # @rbs name: Symbol
    #: (Prism::Node?, Symbol) -> bool
    def self.plain?(body, name)
      return body.nil? unless body.is_a?(Prism::StatementsNode)

      body.body.all? do |one|
        case one
        when Prism::DefNode, Prism::AliasMethodNode then still?(one)
        when Prism::ConstantWriteNode then one.name != name && still?(one.value)
        when Prism::SingletonClassNode then one.expression.is_a?(Prism::SelfNode) && plain?(one.body, name)
        when Prism::CallNode
          given = one.arguments&.arguments || []
          next false unless one.receiver.nil? && one.block.nil?
          next given.one? && given.first.is_a?(Prism::SelfNode) if one.name == :extend

          QUIET.include?(one.name) && given.all? { _1.is_a?(Prism::SymbolNode) || _1.is_a?(Prism::StringNode) || (_1.is_a?(Prism::DefNode) && still?(_1)) }
        else false
        end
      end
    end
    private_class_method :plain?

    # Whether no code of the node, whenever it runs, may put a constant into the
    # module around it: no call of CHANGERS, nothing that opens a body, and no
    # write of a constant, as in `KIND = Robot = Stopper`.
    # @rbs node: Prism::Node
    #: (Prism::Node) -> bool
    def self.still?(node)
      return false if WRITES.any? { node.is_a?(_1) } || (node.is_a?(Prism::CallNode) && CHANGERS.include?(node.name))

      node.compact_child_nodes.all? { still?(_1) }
    end
    private_class_method :still?

    # @rbs node: Prism::Node?
    # @rbs name: Symbol
    # @rbs reads: Array[Prism::ConstantReadNode]
    #: (Prism::Node?, Symbol, Array[Prism::ConstantReadNode]) -> void
    def self.read_alone(node, name, reads)
      reads << node if node.is_a?(Prism::ConstantReadNode) && node.name == name
      node&.compact_child_nodes&.each { read_alone(_1, name, reads) }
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
