# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require "set"
require_relative "../outline"
require_relative "../trees"
require_relative "held_constants"

module Sigfactory
  # The calls of `new` on a constant that no class of the app has:
  #
  #     task :play do
  #       Printer::Runner.new("ruby/rdoc", "4.0.0").print
  #     end
  #
  # Where nothing declares `Printer::Runner`, the checker gives the call no
  # type, and each `initialize` of the app that takes two arguments would
  # count it as one of its own. But a constant gives a class of the app only
  # under a name that some text gives it. So such a call builds an object of
  # a library's class, or raises a NameError.
  #
  # The last name of the constant decides, since the text does not say which
  # module Ruby finds it in. It must be the name of no class, module, or
  # constant that the app writes, and of no superclass of one: a class of a
  # library may build one that inherits from it. Nor may a text spell it in a
  # string or a symbol, since a macro may give a class a name by one, as
  # Active Support's `deprecate_constant "Runner", "::Order"` does.
  #
  # It is pure: the app's texts and the names the booted app gives in, the
  # places of those calls out. It knows Prism and nothing of Steep or files.
  class ForeignClasses
    # @rbs @own: Set[String]
    # @rbs @any: bool

    # Calls that give a constant another value, or make one, by a name that
    # the text may compute.
    GIVERS = %i[stub_const autoload deprecate_constant].freeze #: Array[Symbol]

    # A name of a constant in a string or a symbol.
    SPELLED = /[A-Z]\w*/ #: Regexp

    # Code in a string that gives a constant a value, as
    # `eval("class Tool < Order; end")` does, and the front of code whose
    # name another part of the string gives.
    CODE = /\b(?:class|module)\s+(?:::)?[A-Z]|\b[A-Z]\w*\s*(?:\|\||&&)?=(?![=~>])|\b[A-Z]\w*\s*,[^=\n]*=(?![=~>])/ #: Regexp
    CODE_FRONT = /^\s*(?:class|module)\s+[\w:]*\z/ #: Regexp

    # What a call is said to be made on, by the constant's name.
    # @rbs written: String
    #: (String) -> String
    def self.type(written) = "singleton(::#{written.delete_prefix("::")})"

    # texts are all of the app's, checked or not, and names the classes and
    # modules of the app that the boot gives, with the library's classes that
    # the app's stand below. A library's module builds nothing, so
    # `ActionDispatch::Integration::Runner` says nothing of a `Runner.new`.
    # @rbs texts: Array[String]
    # @rbs names: Array[String]
    #: (Array[String], Array[String]) -> void
    def initialize(texts, names)
      trees = texts.map { Trees.of(_1).value }
      held = HeldConstants.new(trees)
      @any = held.any
      @own = names.to_set { last(_1) } | held.last | texts.flat_map { Outline.constant_writes(_1).compact }
      trees.each { gather(_1) }
    end

    # The places in a text of each `new` on such a constant, with the
    # constant as it is written: a line and the constant, where each `new` on
    # a constant in that line is one.
    # @rbs text: String
    #: (String) -> Hash[Integer, String]
    def calls(text)
      found = {} #: Hash[Integer, String]
      return found if @any

      mixed = Set.new #: Set[Integer]
      waiting = [Trees.of(text).value] #: Array[Prism::Node]
      while (node = waiting.pop)
        waiting.concat(node.compact_child_nodes)
        next unless node.is_a?(Prism::CallNode) && node.name == :new && (constant = node.receiver)

        lines = [node.location.start_line, node.message_loc&.start_line || node.location.start_line].uniq
        if named?(constant) && !@own.include?(last(constant.slice)) then lines.each { found[_1] = constant.slice }
        else mixed.merge(lines)
        end
      end
      found.except(*mixed.to_a)
    end

    private

    # @rbs name: String
    #: (String) -> String
    def last(name) = name.split("::").last.to_s

    # Whether the node is a constant with nothing but constants in front.
    # @rbs node: Prism::Node?
    #: (Prism::Node?) -> bool
    def named?(node) = node.is_a?(Prism::ConstantReadNode) || (node.is_a?(Prism::ConstantPathNode) && (node.parent.nil? || named?(node.parent)))

    # The names that a tree gives a class, or that a class stands below, and
    # whether it answers for a constant that is missing.
    # @rbs tree: Prism::Node
    #: (Prism::Node) -> void
    def gather(tree)
      waiting = [tree]
      while (node = waiting.pop)
        waiting.concat(node.compact_child_nodes)
        case node
        when Prism::ClassNode
          @own << last(node.constant_path.slice)
          constants(node.superclass) if node.superclass
        when Prism::ModuleNode then @own << last(node.constant_path.slice)
        when Prism::DefNode then @any = true if node.name == :const_missing
        when Prism::SymbolNode, Prism::StringNode
          said = node.unescaped.scrub
          @any = true if said.match?(/\bconst_missing\b/) || said.match?(CODE_FRONT)
          @own.merge(said.scan(SPELLED).map(&:to_s)) if !said.match?(/\s/) || said.match?(CODE)
        when Prism::CallNode
          given = node.arguments&.arguments || []
          given.each { constants(_1) } if node.name == :new && node.receiver&.slice.to_s.delete_prefix("::") == "Class"
          @any = true if GIVERS.include?(node.name) && !given.first.nil? && !given.first.is_a?(Prism::SymbolNode) && !given.first.is_a?(Prism::StringNode)
        end
      end
    end

    # The last name of each constant in the node.
    # @rbs node: Prism::Node
    #: (Prism::Node) -> void
    def constants(node)
      waiting = [node]
      while (one = waiting.pop)
        waiting.concat(one.compact_child_nodes)
        @own << one.name.to_s if one.is_a?(Prism::ConstantReadNode) || one.is_a?(Prism::ConstantPathNode)
      end
    end
  end
end
