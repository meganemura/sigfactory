# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require_relative "closed_world"
require_relative "redefined"
require_relative "trees"
require "set"

module Sigfactory
  # Whether `Book[...]` of a class that Data.define or Struct.new makes is
  # still the method Ruby gave it, which hands its arguments on as
  # `Book.new(...)` does: Ruby defines both names with one function. What a
  # signature says of the arguments of new then holds for []. Pure: texts
  # in, an answer out. It lists what is known to leave the two alone, and
  # any other text that may define one of the names says no. It knows Prism
  # through the definitions, and nothing of Steep or files.
  module OwnBrackets
    # The two names of the function.
    NAMES = %w[new []].freeze #: Array[String]

    # The classes whose methods a class of records answers, or stands on.
    ABOVE = %w[Data Struct Class Module Object Kernel BasicObject].freeze #: Array[String]

    # The last names of the classes that the texts give one of the two
    # methods on the class itself, and of those with a class below, which
    # answers [] with an initialize of its own. nil where some text may
    # give any class one of the two.
    # @rbs texts: Hash[String, String]
    #: (Hash[String, String]) -> Set[String]?
    def self.taken(texts)
      found = inherited(texts) or return nil
      classes = nil #: Set[String]?
      Redefined.definitions(texts).each do |definition|
        next unless definition.names.nil? || NAMES.any? { ClosedWorld.gives?(definition, _1) }

        owners = definition.owners&.map { _1.split("::").last.to_s } or return nil
        return nil if owners.empty? || !(owners & ABOVE).empty?

        # A module's method reaches every class that takes the module, and
        # the definitions do not say which do.
        plain = (classes ||= plain_classes(texts))
        return nil unless owners.all? { plain.include?(_1) }

        found.merge(owners) unless definition.singleton == false
      end
      found
    end

    # The calls on a class that give no way to put a class below it.
    CALLS = %i[new [] define members === == name to_s inspect instance_method method_defined? instance_methods].freeze #: Array[Symbol]

    # The calls that only ask of the class they are handed.
    ASKED = %i[is_a? kind_of? instance_of? === ==].freeze #: Array[Symbol]

    # The last names of the constants that a class of the texts may inherit
    # from, nil where a text makes a class below a value it does not name.
    # It lists the uses of a constant that hand its class to nothing: a
    # call on it, a question, and its own opening. Any other use, as a
    # superclass, a value of another constant, or what a method gives, may
    # lead to a class below, and so may a text that spells the name.
    # @rbs texts: Hash[String, String]
    #: (Hash[String, String]) -> Set[String]?
    def self.inherited(texts)
      found = Set.new #: Set[String]
      texts.each_value do |text|
        nodes = Trees.nodes(Trees.of(text).value)
        return nil if nodes.any? { below_unnamed?(_1) }

        plain = nodes.flat_map { plain_uses(_1) }.compact.to_set(&:object_id)
        nodes.each do |node|
          case node
          when Prism::ConstantReadNode, Prism::ConstantPathNode then found << node.name.to_s unless plain.include?(node.object_id)
          when Prism::SymbolNode, Prism::StringNode then found << node.unescaped.split("::").last.to_s if node.unescaped.match?(/\A(?:::)?[A-Z]\w*(?:::[A-Z]\w*)*\z/)
          end
        end
      end
      found
    end

    # The constants in a node that it only opens, calls, or asks about, and
    # the front of a longer name.
    # @rbs node: Prism::Node
    #: (Prism::Node) -> Array[Prism::Node?]
    def self.plain_uses(node)
      case node
      when Prism::ClassNode, Prism::ModuleNode then [node.constant_path]
      when Prism::ConstantPathNode then [node.parent]
      when Prism::WhenNode then node.conditions.to_a
      when Prism::RescueNode then node.exceptions.to_a
      when Prism::InNode, Prism::MatchPredicateNode, Prism::MatchRequiredNode then [node.pattern]
      when Prism::AlternationPatternNode then [node.left, node.right]
      when Prism::CapturePatternNode then [node.value]
      when Prism::ArrayPatternNode, Prism::HashPatternNode, Prism::FindPatternNode then [node.constant]
      when Prism::CallNode
        asked = ASKED.include?(node.name) ? node.arguments&.arguments.to_a : [] #: Array[Prism::Node?]
        CALLS.include?(node.name) ? [node.receiver, *asked] : asked
      else [] #: Array[Prism::Node?]
      end
    end

    # Whether a node makes a class below a value that is no constant.
    # Data.define and Struct.new give a class that no text holds yet.
    # @rbs node: Prism::Node
    #: (Prism::Node) -> bool
    def self.below_unnamed?(node)
      above =
        case node
        when Prism::ClassNode then node.superclass
        when Prism::CallNode then node.arguments&.arguments&.first if node.name == :new && node.receiver&.slice&.delete_prefix("::") == "Class"
        end
      case above
      when nil, Prism::ConstantReadNode, Prism::ConstantPathNode then false
      when Prism::CallNode
        made = "#{above.receiver&.slice&.delete_prefix("::")}.#{above.name}"
        # `ActiveRecord::Migration[8.1]` is a class of the library's.
        !(%w[Data.define Struct.new].include?(made) || (above.name == :[] && above.arguments&.arguments.to_a.all?(Prism::FloatNode)))
      else true
      end
    end

    # The last names that the texts open as a class and never as a module.
    # @rbs texts: Hash[String, String]
    #: (Hash[String, String]) -> Set[String]
    def self.plain_classes(texts)
      classes = Set.new #: Set[String]
      modules = Set.new #: Set[String]
      texts.each_value do |text|
        Trees.nodes(Trees.of(text).value).each do |node|
          case node
          when Prism::ClassNode then classes << node.constant_path.slice.split("::").last.to_s
          when Prism::ModuleNode then modules << node.constant_path.slice.split("::").last.to_s
          end
        end
      end
      classes - modules
    end
  end
end
