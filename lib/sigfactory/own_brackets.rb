# frozen_string_literal: true
# rbs_inline: enabled

require "prism"
require_relative "closed_world"
require_relative "redefined"
require_relative "trees"
require "set"

module Sigfactory
  # Whether `Book[...]` of a class that Data.define or Struct.new makes is
  # still the method Ruby gave it, which takes what `Book.new(...)` takes:
  # Ruby defines both names with one function. A signature written for new
  # then holds for []. Pure: texts in, an answer out. It lists what is
  # known to leave the two alone, and any other text that may define one of
  # the names says no. It knows Prism through the definitions, and nothing
  # of Steep or files.
  module OwnBrackets
    # The two names of the function.
    NAMES = %w[new []].freeze #: Array[String]

    # The classes whose methods a class of records answers, or stands on.
    ABOVE = %w[Data Struct Class Module Object Kernel BasicObject].freeze #: Array[String]

    # The last names of the classes that the texts give one of the two
    # methods on the class itself, or nil where some text may give one to
    # any class.
    # @rbs texts: Hash[String, String]
    #: (Hash[String, String]) -> Set[String]?
    def self.taken(texts)
      found = Set.new #: Set[String]
      classes = nil #: Set[String]?
      Redefined.definitions(texts).each do |definition|
        next unless definition.names.nil? || NAMES.any? { ClosedWorld.gives?(definition, _1) }

        owners = definition.owners&.map { _1.split("::").last.to_s } or return nil
        return nil unless (owners & ABOVE).empty?

        # A module's method reaches every class that takes the module, and
        # the definitions do not say which do.
        plain = (classes ||= plain_classes(texts))
        return nil unless owners.all? { plain.include?(_1) }

        found.merge(owners) unless definition.singleton == false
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
