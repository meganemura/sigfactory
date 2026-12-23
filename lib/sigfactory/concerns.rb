# frozen_string_literal: true
# rbs_inline: enabled

require_relative "outline"

module Sigfactory
  # What ActiveSupport::Concern does to a class or module that includes a
  # concern, read from the text of a project that nothing boots: the class
  # is extended with the concern's ClassMethods, and the statements of the
  # concern's `included` block run on it. A concern that another concern
  # includes waits for the first class or module that is none.
  #
  # Pure: the outlines of the project in (Outline.of with concerns), the
  # same outlines with what each includer gains out. It reads no file and
  # no text, and knows neither Steep nor Rails beyond Concern itself.
  module Concerns
    CONCERN = "ActiveSupport::Concern" #: String

    # @rbs outlines: Array[Outline::Namespace]
    # @rbs known: ^(String) -> bool
    # @rbs resolve: ^(Outline::Reference, ^(String) -> bool) -> String
    #: (Array[Outline::Namespace], ^(String) -> bool, ^(Outline::Reference, ^(String) -> bool) -> String) -> Array[Outline::Namespace]
    def self.applied(outlines, known, resolve)
      blocks, outlines = outlines.partition { _1.name.end_with?(Outline::INCLUDED_BLOCK) }
      blocks = blocks.group_by { _1.name.delete_suffix(Outline::INCLUDED_BLOCK) }
      names = outlines.to_set(&:name)
      extended = outlines.group_by(&:name).select { |_, parts| parts.any? { |part| part.extends.any? { resolve.(_1, known) == CONCERN } } }
      mixed = Hash.new { |hash, key| hash[key] = [] } #: Hash[String, Array[String]]
      outlines.each { |outline| mixed[outline.name] |= outline.includes.map { resolve.(_1, known) } }
      done = Set.new #: Set[String]
      outlines.map do |outline|
        next outline if extended.key?(outline.name) || !done.add?(outline.name)

        run = concerns(mixed[outline.name], extended.keys.to_set, mixed, blocks, known, resolve)
        run.empty? ? outline : gained(outline, outlines, run, blocks, names)
      end
    end

    # The concerns that act on what includes the modules, in the order that
    # they do: those a concern includes itself come before it, and those its
    # block includes after it.
    # @rbs modules: Array[String]
    # @rbs all: Set[String]
    # @rbs mixed: Hash[String, Array[String]]
    # @rbs blocks: Hash[String, Array[Outline::Namespace]]
    # @rbs known: ^(String) -> bool
    # @rbs resolve: ^(Outline::Reference, ^(String) -> bool) -> String
    # @rbs seen: Set[String]
    #: (Array[String], Set[String], Hash[String, Array[String]], Hash[String, Array[Outline::Namespace]], ^(String) -> bool, ^(Outline::Reference, ^(String) -> bool) -> String, ?Set[String]) -> Array[String]
    def self.concerns(modules, all, mixed, blocks, known, resolve, seen = Set.new)
      modules.select { all.include?(_1) && seen.add?(_1) }.flat_map do |name|
        later = blocks.fetch(name, []).flat_map(&:includes).map { resolve.(_1, known) }
        [*concerns(mixed[name], all, mixed, blocks, known, resolve, seen), name, *concerns(later, all, mixed, blocks, known, resolve, seen)]
      end
    end

    # One outline with what the concerns give it. A method that its own
    # text defines stays as it is there.
    # @rbs outline: Outline::Namespace
    # @rbs outlines: Array[Outline::Namespace]
    # @rbs run: Array[String]
    # @rbs blocks: Hash[String, Array[Outline::Namespace]]
    # @rbs names: Set[String]
    #: (Outline::Namespace, Array[Outline::Namespace], Array[String], Hash[String, Array[Outline::Namespace]], Set[String]) -> Outline::Namespace
    def self.gained(outline, outlines, run, blocks, names)
      parts = run.flat_map { blocks.fetch(_1, []) }
      sides = run.map { "#{_1}::ClassMethods" }.select { names.include?(_1) }.map { Outline::Reference.new(path: "::#{_1}", nesting: []) }
      own = outlines.select { _1.name == outline.name }.flat_map(&:defined_methods).to_set { [_1.singleton, _1.name] }
      made = parts.flat_map(&:defined_methods).to_h { [[_1.singleton, _1.name], _1.with(attribute_writer: false)] }
      outline.with(
        includes: parts.flat_map(&:includes).uniq | outline.includes,
        extends: (sides + parts.flat_map(&:extends)).uniq | outline.extends,
        defined_methods: outline.defined_methods + made.reject { |key, _| own.include?(key) }.values
      )
    end
  end
end
