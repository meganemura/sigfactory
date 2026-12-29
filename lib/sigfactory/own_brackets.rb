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

    # The last names of the constants that a class of the texts may inherit
    # from, nil where a text makes a class below a value it does not name.
    # @rbs texts: Hash[String, String]
    #: (Hash[String, String]) -> Set[String]?
    def self.inherited(texts)
      found = Set.new #: Set[String]
      texts.each_value do |text|
        Trees.nodes(Trees.of(text).value).each do |node|
          above =
            case node
            when Prism::ClassNode then node.superclass
            when Prism::CallNode then node.arguments&.arguments&.first if node.name == :new && node.receiver&.slice&.delete_prefix("::") == "Class"
            end
          next unless above

          names = Trees.nodes(above).filter_map { _1.name.to_s if _1.is_a?(Prism::ConstantReadNode) || _1.is_a?(Prism::ConstantPathNode) }
          return nil if names.empty?

          found.merge(names)
        end
      end
      found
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
