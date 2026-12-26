# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require_relative "../closed_world"
require_relative "../trees"

module Sigfactory
  # Which names of the texts may stand for a class or a module that has
  # another name. After `Top = ActionController::Base`, `class Top` opens
  # the class that the constant holds, and so does `class AC::Base` after
  # `AC = ActionController`. A reader that takes the name for the class
  # would miss what the body defines. It is pure: the texts' trees in,
  # answers about names out. It knows Prism and nothing of files, Rails, or
  # what else a text defines.
  class HeldConstants
    # The calls that give a class or a module no text names otherwise, so
    # the constant is its name.
    MAKERS = %w[Class.new Module.new Struct.new Data.define].freeze #: Array[String]

    # The values that hold no class or module.
    PLAIN = [Prism::StringNode, Prism::InterpolatedStringNode, Prism::SymbolNode, Prism::InterpolatedSymbolNode, Prism::IntegerNode, Prism::FloatNode, Prism::RationalNode, Prism::ImaginaryNode,
             Prism::RegularExpressionNode, Prism::InterpolatedRegularExpressionNode, Prism::ArrayNode, Prism::HashNode, Prism::RangeNode, Prism::NilNode, Prism::TrueNode, Prism::FalseNode, Prism::LambdaNode].freeze #: Array[Class]

    # @rbs @full: Set[String]
    # @rbs @anywhere: Set[String]
    # @rbs @writes: Hash[String, Array[String?]]

    # The last name of each constant that may hold one of another name.
    attr_reader :last #: Set[String]

    # Whether any constant may.
    attr_reader :any #: bool

    # The full name of each write of a constant, by its last name: nil where
    # the text does not show the module, or gives it something else than a new
    # class of its own.
    attr_reader :writes #: Hash[String, Array[String?]]

    # @rbs trees: Array[Prism::Node]
    #: (Array[Prism::Node]) -> void
    def initialize(trees)
      @writes = {}
      # By full name where the text gives one, by last name for each, and by
      # last name where it does not say which module gets the constant.
      @full = Set.new
      @last = Set.new
      @anywhere = Set.new
      @any = false
      trees.each { read(_1, []) }
    end

    # Whether a constant, as a text writes it, may hold a class or a module
    # of another name, or one of the modules in front of it may. A superclass
    # may hold the constant that a text reads, so the last name decides.
    # @rbs written: String
    #: (String) -> bool
    def held?(written)
      @any || written.split("::").any? { @last.include?(_1) }
    end

    # Whether the header of a class or module body may open one of another
    # name. A header finds its last name in the module around it alone, not
    # in one above it, so the full name decides there. Around are the full
    # names of the bodies it stands in, innermost last.
    # @rbs written: String
    # @rbs around: Array[String]
    #: (String, Array[String]) -> bool
    def opened?(written, around)
      *before, last = written.delete_prefix("::").split("::")
      return true if @any || @anywhere.include?(last.to_s) || before.any? { @last.include?(_1) }

      names = before.empty? && !written.start_with?("::") ? [[*around.last, last].join("::")] : HeldConstants.places(written, around)
      names.any? { @full.include?(_1) }
    end

    # The full names that a constant may have from where it is written.
    # @rbs written: String
    # @rbs around: Array[String]
    #: (String, Array[String]) -> Array[String]
    def self.places(written, around)
      return [written.delete_prefix("::")] if written.start_with?("::")

      [written, *around.map { "#{_1}::#{written}" }]
    end

    private

    # @rbs node: Prism::Node
    # @rbs around: Array[String]
    #: (Prism::Node, Array[String]) -> void
    def read(node, around)
      case node
      when Prism::ClassNode, Prism::ModuleNode
        written = node.constant_path.slice
        around += [written.start_with?("::") ? written.delete_prefix("::") : [*around.last, written].join("::")]
      when Prism::ConstantWriteNode, Prism::ConstantOrWriteNode, Prism::ConstantAndWriteNode, Prism::ConstantOperatorWriteNode
        hold(node.name.to_s, around, node.value)
      when Prism::ConstantTargetNode then hold(node.name.to_s, around, nil)
      when Prism::ConstantPathWriteNode, Prism::ConstantPathOrWriteNode, Prism::ConstantPathAndWriteNode, Prism::ConstantPathOperatorWriteNode
        reach(node.target, around, node.value)
      when Prism::ConstantPathTargetNode then reach(node, around, nil)
      when Prism::CallNode then set(node, around)
      end
      node.compact_child_nodes.each { read(_1, around) }
    end

    # @rbs name: String
    # @rbs around: Array[String]
    # @rbs value: Prism::Node?
    #: (String, Array[String], Prism::Node?) -> void
    def hold(name, around, value)
      full = [*around.last, name].join("::")
      (@writes[name] ||= []) << (full if made?(value))
      return if value && !other?(value)

      @last << name
      @full << full
    end

    # A constant of the module that a path names, or of one that only the
    # run knows, as `self::Top` does in a method.
    # @rbs target: Prism::ConstantPathNode | Prism::ConstantPathTargetNode
    # @rbs around: Array[String]
    # @rbs value: Prism::Node?
    #: (Prism::ConstantPathNode | Prism::ConstantPathTargetNode, Array[String], Prism::Node?) -> void
    def reach(target, around, value)
      name = target.name&.to_s
      (@writes[name] ||= []) << nil if name
      return if name.nil? || (value && !other?(value))

      @last << name
      parent = target.parent
      if parent.nil? || constant?(parent) then @full.merge(HeldConstants.places(parent.nil? ? "::#{name}" : target.slice, around))
      else @anywhere << name
      end
    end

    # A const_set, by its name, a send, or a method object, and a string that
    # runs as code. One whose name the text does not give may set any.
    # @rbs node: Prism::CallNode
    # @rbs around: Array[String]
    #: (Prism::CallNode, Array[String]) -> void
    def set(node, around)
      name, given = Redefined.sent(node)
      if ClosedWorld::METHOD_OBJECTS.include?(name) then @any = true if literal(given.first) == "const_set"
      elsif name == :const_set
        return if given.empty?

        word = literal(given.first)&.split("::")&.last or return @any = true
        (@writes[word] ||= []) << nil
        @last << word
        @anywhere << word
      elsif ClosedWorld::STRING_EVALS.include?(name) && (code = literal(given.first))
        parsed = Trees.parse(code)
        # The string runs in a body that the text around it may not name.
        within = HeldConstants.new([parsed.value])
        @any ||= within.any
        within.writes.each_key { (@writes[_1] ||= []) << nil }
        @last.merge(within.last)
        @anywhere.merge(within.last)
      end
    end

    # Whether a value may be a class or a module that has another name.
    # @rbs value: Prism::Node
    #: (Prism::Node) -> bool
    def other?(value)
      return false if PLAIN.any? { value.is_a?(_1) }
      return true unless value.is_a?(Prism::CallNode)
      return other?(value.receiver || value) if value.name == :freeze && value.arguments.nil? && value.receiver

      !made?(value)
    end

    # Whether a value is a class or a module that the constant names.
    # @rbs value: Prism::Node?
    #: (Prism::Node?) -> bool
    def made?(value) = value.is_a?(Prism::CallNode) && MAKERS.include?("#{value.receiver&.slice&.delete_prefix("::")}.#{value.name}")

    # @rbs node: Prism::Node
    #: (Prism::Node) -> bool
    def constant?(node) = node.is_a?(Prism::ConstantReadNode) || (node.is_a?(Prism::ConstantPathNode) && ((parent = node.parent).nil? || constant?(parent)))

    # @rbs node: Prism::Node?
    #: (Prism::Node?) -> String?
    def literal(node) = node.is_a?(Prism::SymbolNode) || node.is_a?(Prism::StringNode) ? node.unescaped : nil

  end
end
