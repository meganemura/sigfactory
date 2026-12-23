# frozen_string_literal: true
# rbs_inline: enabled

require "set"
require_relative "redefined"

module Sigfactory
  # Pure: the methods to type, every definition the texts make, and what
  # the booted app says of its writers in; the attribute writers that give
  # back the argument they are handed, out. Ruby's `attr_writer` and Active
  # Support's `mattr_writer` store the argument and return it, whatever it
  # is, so the type of such a method is `[Value] (Value) -> Value` with
  # nothing to infer. The checker reads no def of it.
  #
  # A writer answers to the same question as a def of its name and owner:
  # whether another definition may take its place (Redefined). It also asks
  # whether the macro is the one Ruby or Active Support gives.
  module KeptArguments
    # The type a decision holds for "the argument itself". Signatures
    # writes it with its type parameter.
    TYPE = "Value" #: String

    MACROS = %w[attr_writer attr_accessor mattr_writer mattr_accessor cattr_writer cattr_accessor].freeze #: Array[String]

    # What every class answers a macro from.
    ROOTS = %w[Module Class Object Kernel BasicObject].freeze #: Array[String]

    # among holds the definitions that count: the texts' own, and those of
    # other files that may run after the boot. ancestors gives each class
    # of the texts with the ones above it. booted gives the instance
    # writers of each class or module the app booted, with whether Ruby
    # made the method that stands there: it settles which macro ran.
    # @rbs methods: Array[Results::Method]
    # @rbs among: Array[Redefined::Definition]
    # @rbs ancestors: Hash[String, Array[String]]
    # @rbs booted: Hash[[String, String], bool]
    #: (Array[Results::Method], Array[Redefined::Definition], ?ancestors: Hash[String, Array[String]], ?booted: Hash[[String, String], bool]) -> Set[[String, String, bool]]
    def self.decide(methods, among, ancestors: {}, booted: {})
      writers = methods.select { _1.name.end_with?("=") }
      made = among.select { MACROS.include?(_1.label) && _1.settled && _1.names&.all?(String) }
      return Set.new if writers.empty? || made.empty?

      classes = ancestors.keys.to_set { _1.delete_prefix("::") }

      writers.filter_map do |method|
        owner = method.owner.delete_prefix("::")
        mine = made.select { _1.names&.include?(method.name) && _1.owners&.include?(owner) && [nil, method.singleton].include?(_1.singleton) }
        next if mine.empty?

        ruby = method.singleton ? nil : booted.fetch([method.owner, method.name], nil)
        next if ruby == false && mine.any? { _1.label.start_with?("attr_") }

        above = ancestors.fetch(method.owner, []).map { _1.delete_prefix("::") }
        next if !ruby && mine.map(&:label).uniq.any? { |macro| among.any? { |each| gives_macro?(each, macro, [owner, *above], classes) } }
        next if among.any? { |other| replaces?(other, mine, owner, method) }

        [method.owner, method.name, method.singleton] #: [String, String, bool]
      end.to_set
    end

    # Whether a definition may put another method in the writer's place.
    # @rbs other: Redefined::Definition
    # @rbs mine: Array[Redefined::Definition]
    # @rbs owner: String
    # @rbs method: Results::Method
    #: (Redefined::Definition, Array[Redefined::Definition], String, Results::Method) -> bool
    def self.replaces?(other, mine, owner, method)
      return false if mine.any? { _1.equal?(other) }

      row = mine.fetch(0).with(names: [method.name], owners: [owner], singleton: method.singleton)
      Redefined.same?(row, other) && mine.none? { Redefined.before?(other, _1) }
    end

    # Whether a definition may be the macro that the body of a class calls.
    # A module may be extended into any class, so a name it leaves open
    # counts; one on a class counts for that class and those below it.
    # @rbs definition: Redefined::Definition
    # @rbs macro: String
    # @rbs line: Array[String]
    # @rbs classes: Set[String]
    #: (Redefined::Definition, String, Array[String], Set[String]) -> bool
    def self.gives_macro?(definition, macro, line, classes)
      names = definition.names
      return names.any? { _1.is_a?(Regexp) ? _1.match?(macro) : _1 == macro } if names

      owners = definition.owners or return true
      return true if owners.any? { ROOTS.include?(_1) }
      return true if owners.none? { classes.include?(_1) }

      definition.singleton != false && owners.any? { line.include?(_1) }
    end
  end
end
