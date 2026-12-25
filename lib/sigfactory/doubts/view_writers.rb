# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require_relative "../assigned"
require_relative "../trees"

module Sigfactory
  # The methods of a view that write one of its variables while it renders.
  # A template tests `@story` and reads it again below, and the checker takes
  # the second read as not nil. That is true only where nothing between the
  # two can write the variable, so the caller asks here which names of a
  # template may. It is pure: the texts in, the names out. It knows Prism and
  # nothing of files or the booted app. A write by the variable's name
  # (`instance_variable_set`) is another rule's question.
  class ViewWriters
    # One method that a view may answer: its name, its def, and the module it
    # stands in, none for a block given to `helper`.
    Entry = Data.define(
      :owner, #: String?
      :name, #: String
      :node, #: Prism::DefNode
      :words, #: Set[String]
      :computed #: bool
    )

    # The calls that run a method by a name they are given.
    BY_NAME = %i[send public_send __send__ try try! method public_method instance_method].to_set.freeze #: Set[Symbol]
    # The calls that run code no name stands for.
    ANY_CODE = %i[eval instance_eval instance_exec class_eval class_exec module_eval module_exec to_proc].to_set.freeze #: Set[Symbol]
    # The words without which no text holds one of either.
    COMPUTING = /\b(?:#{(BY_NAME + ANY_CODE).map { Regexp.escape(_1.to_s) }.join("|")})(?!\w)/ #: Regexp
    # The calls that define a writer.
    WRITERS = %i[attr_writer attr_accessor attr].to_set.freeze #: Set[Symbol]
    # The classes whose objects pass a call on self to another object.
    PASSES_ON = /\b(?:SimpleDelegator|DelegateClass|Delegator|BasicObject)\b|\bmethod_missing\b/ #: Regexp
    WORD = /[a-z_][A-Za-z0-9_]*[?!]?/ #: Regexp

    # @rbs @entries: Array[Entry]
    # @rbs @loose: Hash[String, Set[String?]] -- a variable written outside a def, with the modules that do
    # @rbs @on_view: ^(String) -> bool
    # @rbs @called: Set[String]
    # @rbs @named: Set[String]
    # @rbs @found: Hash[String, Array[String]?]

    # @rbs texts: Hash[String, String]
    # @rbs &on_view: (String) -> bool -- whether a view may have the module in it
    #: (Hash[String, String]) { (String) -> bool } -> void
    def initialize(texts, &on_view)
      @entries = []
      @loose = {}
      @on_view = on_view
      @called = Set.new
      @named = Set.new
      @found = {}
      texts.each_value do |text|
        read(Trees.parse(text).value, around: [], module_of: false, passes: text.scrub.match?(PASSES_ON), told: false)
      end
      owners = [*@entries.map(&:owner), *@loose.values.flat_map(&:to_a)].compact.uniq
      apart = owners.reject(&on_view).to_set
      # A module that no view has, such as a concern of the controllers, writes
      # on another object.
      @entries.reject! { apart.include?(_1.owner) }
      @loose.each_value { |modules| modules.reject! { apart.include?(_1) } }
    end

    # The names of the methods that may write the variable, however far, none
    # where nothing does, and nil where a write has no name to look for.
    # @rbs variable: String
    #: (String) -> Array[String]?
    def names(variable)
      return @found[variable] if @found.key?(variable)

      @found[variable] = names_of(variable)
    end

    # Whether the code of a template may run one of the methods.
    # @rbs code: String
    # @rbs names: Array[String]
    #: (String, Array[String]) -> bool
    def self.run_by?(code, names)
      return false if names.empty?
      return true if code.scan(WORD).any? { names.include?(_1) }

      code.match?(COMPUTING) && computed?(Trees.parse(code).value)
    end

    # Whether the code runs a method whose name it does not spell out.
    # @rbs tree: Prism::Node
    #: (Prism::Node) -> bool
    def self.computed?(tree)
      nodes = [tree] #: Array[Prism::Node]
      while (node = nodes.pop)
        if node.is_a?(Prism::CallNode)
          return true if ANY_CODE.include?(node.name)
          return true if BY_NAME.include?(node.name) && !spelled?(node)
        end
        nodes.concat(node.compact_child_nodes)
      end
      false
    end

    # A call with no argument is a method of the app's own by that name, or
    # `try { }`, whose block the text holds.
    # @rbs call: Prism::CallNode
    #: (Prism::CallNode) -> bool
    def self.spelled?(call)
      first = call.arguments&.arguments&.first or return !call.block.is_a?(Prism::BlockArgumentNode)
      first.is_a?(Prism::SymbolNode) || first.is_a?(Prism::StringNode)
    end

    private

    # @rbs variable: String
    #: (String) -> Array[String]?
    def names_of(variable)
      return if @loose.fetch(variable, nil)&.any?

      found = @entries.select { Assigned::Code.writes(_1.node).include?(variable.to_sym) }.map(&:name).uniq
      return found if found.empty?

      # A method that computes a name may run one of them.
      found |= @entries.select(&:computed).map(&:name)
      loop do
        more = @entries.select { |entry| !found.include?(entry.name) && found.any? { entry.words.include?(_1) } }.map(&:name).uniq
        break if more.empty?

        found += more
      end
      found unless found.any? { @called.include?(_1) || @named.include?(_1) }
    end

    # Reads the defs that a view may answer, those of a module and of a block
    # given to `helper`, and what else could run one or write a variable.
    # @rbs node: Prism::Node
    # @rbs around: Array[String] -- the classes and modules around the node, or none inside a module with no name
    # @rbs module_of: bool
    # @rbs passes: bool -- whether a call on self may go to another object
    # @rbs told: bool -- whether the node is in a def whose words count
    #: (Prism::Node, around: Array[String], module_of: bool, passes: bool, told: bool) -> void
    def read(node, around:, module_of:, passes:, told:)
      owner = "::#{around.join("::")}" if module_of && around.any?
      case node
      when Prism::ModuleNode, Prism::ClassNode
        module_of = node.is_a?(Prism::ModuleNode)
        told = false unless module_of
        around += [node.constant_path.slice.delete_prefix("::")]
      when Prism::SymbolNode, Prism::StringNode then @named << node.unescaped
      when Prism::DefNode
        # `def self.start` is the module's own, and no view answers it. A def
        # that it writes in a block stands in what it is given.
        view_def = module_of && node.receiver.nil?
        words = node.slice.scan(WORD).filter_map { |one| one if one.is_a?(String) }.to_set
        @entries << Entry.new(owner:, name: node.name.to_s, node:, words:, computed: node.slice.match?(COMPUTING) && ViewWriters.computed?(node)) if view_def
      when Prism::CallNode
        # An object that holds the view may run its methods.
        @called << node.name.to_s if !told && (passes || !(node.receiver.nil? || node.receiver.is_a?(Prism::SelfNode)))
        if node.block && (node.name == :helper || (node.name == :new && node.receiver&.slice&.delete_prefix("::") == "Module"))
          module_of = true
          around = [] #: Array[String]
          owner = nil
        end
        (node.arguments&.arguments || []).each { (@loose["@#{_1.unescaped}"] ||= Set.new) << owner if _1.is_a?(Prism::SymbolNode) || _1.is_a?(Prism::StringNode) } if module_of && WRITERS.include?(node.name)
      else
        Assigned::Code.written_names([node]).each { (@loose[_1.to_s] ||= Set.new) << owner } if module_of
      end
      if view_def
        module_of = false
        told = true
      end
      node.compact_child_nodes.each { |child| read(child, around:, module_of:, passes:, told:) }
    end
  end
end
