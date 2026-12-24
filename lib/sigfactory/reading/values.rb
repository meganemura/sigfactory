# frozen_string_literal: true
# rbs_inline: enabled

require "set"

module Sigfactory
  module Reading
    # A value that the reading does not know, with the first reason. It takes
    # in every value that meets it.
    Unknown = Data.define(
      :why #: String
    )

    # One class that a value may be of. Where `itself` holds, the value is
    # that class or module and no object of it; where `exact` holds, it is of
    # no class below.
    Atom = Data.define(
      :itself, #: bool
      :name, #: String
      :exact #: bool
    )

    # Where Ruby finds a method: the class or module that defines it, on
    # which side, and the place of its text (0 for one with no text).
    Entry = Data.define(
      :owner, #: String
      :itself, #: bool
      :name, #: Symbol
      :place #: [String, Integer, Symbol] | Integer
    )

    # A block that a call gives, with what it returns. A call that gives none
    # has nil in its place, and one that may give one has :any.
    Block = Data.define(
      :value #: Unknown | Set[Atom]
    )

    # What a call passes: the positional values, and the keywords by name,
    # nil where some keyword is not known. A call of which nothing is known
    # has nil in its place.
    Given = Data.define(
      :positional, #: Array[Unknown | Set[Atom]]
      :keywords #: Hash[Symbol, Unknown | Set[Atom]]?
    )

    # Pure: the values a reading works with, each a set of the classes it may
    # be of, or unknown. The empty set is the value of code that gives none.
    # It knows no Prism, no RBS, and no files.
    module Values
      NONE = Set.new.freeze #: Set[Atom]
      # Every object is one of these, so they say nothing of a class.
      ROOTS = %w[Object BasicObject Kernel].freeze #: Array[String]
      FALSY = %w[NilClass FalseClass].freeze #: Array[String]

      # @rbs name: String
      # @rbs exact: bool
      #: (String, ?exact: bool) -> Set[Atom]
      def self.one(name, exact: true) = Set[Atom.new(itself: false, name: name, exact: exact)].freeze

      NIL = one("NilClass") #: Set[Atom]
      TRUE = one("TrueClass") #: Set[Atom]
      FALSE = one("FalseClass") #: Set[Atom]
      BOOL = (TRUE | FALSE).freeze #: Set[Atom]
      # What an unknown value is where a test says that it does not hold.
      NOT = (NIL | FALSE).freeze #: Set[Atom]

      # @rbs why: String
      #: (String) -> Unknown
      def self.unknown(why) = Unknown.new(why: why)

      # @rbs one: Unknown | Set[Atom]
      # @rbs other: Unknown | Set[Atom]
      #: (Unknown | Set[Atom], Unknown | Set[Atom]) -> (Unknown | Set[Atom])
      def self.join(one, other)
        return one if one.is_a?(Unknown)
        return other if other.is_a?(Unknown)
        return one if one.superset?(other)

        other.superset?(one) ? other : (one | other).freeze
      end

      # Whether the value is more than it was, where a reason counts for none.
      # @rbs now: Unknown | Set[Atom]
      # @rbs before: Unknown | Set[Atom]
      #: (Unknown | Set[Atom], Unknown | Set[Atom]) -> bool
      def self.moved?(now, before) = now.is_a?(Unknown) ? !before.is_a?(Unknown) : now != before

      # @rbs atom: Atom
      # @rbs names: Array[String]
      #: (Atom, Array[String]) -> bool
      def self.object_of?(atom, names) = !atom.itself && names.include?(atom.name)

      # @rbs value: Unknown | Set[Atom]
      #: (Unknown | Set[Atom]) -> (Unknown | Set[Atom])
      def self.truthy(value) = value.is_a?(Unknown) ? value : value.reject { object_of?(_1, FALSY) }.to_set.freeze

      # @rbs value: Unknown | Set[Atom]
      #: (Unknown | Set[Atom]) -> Set[Atom]
      def self.falsy(value) = value.is_a?(Unknown) ? NOT : value.select { object_of?(_1, FALSY) }.to_set.freeze

      # @rbs value: Set[Atom]
      #: (Set[Atom]) -> bool
      def self.nilable?(value) = value.any? { object_of?(_1, ["NilClass"]) }

      # @rbs value: Set[Atom]
      #: (Set[Atom]) -> Set[Atom]
      def self.some(value) = value.reject { object_of?(_1, ["NilClass"]) }.to_set.freeze
    end
  end
end
