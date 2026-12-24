# frozen_string_literal: true
# rbs_inline: enabled

module Sigfactory
  module Reading
    # What code that runs after the boot may put ahead of a method that the
    # booted app answered with: a definition, a module mixed in, or a helper
    # given to the views. The lookup shows none of them. It is pure: the
    # caller says what the texts hold, and it knows neither texts nor bodies.
    class Late
      # The class whose objects are the views.
      VIEW = "ActionView::Base" #: String

      # @rbs @definitions: Array[Redefined::Definition]
      # @rbs @mixins: Array[[String?, String?]]?
      # @rbs @derived: Set[String]
      # @rbs @helpers: Set[String]?
      # @rbs @named: Hash[Classes, Hash[String, Array[String]]]
      # @rbs @lines: Hash[[Classes, Atom], Set[String]]

      # @rbs definitions: Array[Redefined::Definition] -- those that the boot did not run
      # @rbs mixins: Array[[String?, String?]]? -- each module mixed in later, after what it goes into, both by their last names (ClosedWorld.mixins_later), nil where it may be any, and nil for any at all
      # @rbs derived: Set[String] -- the last names of the classes that a text puts below another
      # @rbs helpers: Set[String]? -- the app's helper modules where a view may get another helper later, nil where none does
      #: (Array[Redefined::Definition], mixins: Array[[String?, String?]]?, derived: Set[String], helpers: Set[String]?) -> void
      def initialize(definitions, mixins:, derived:, helpers:)
        @definitions = definitions
        @mixins = mixins
        @derived = derived
        @helpers = helpers
        @named = {}
        @lines = {}
      end

      # Whether another method may answer in place of the entry on the value.
      # @rbs entry: Entry
      # @rbs on: Set[Atom]
      # @rbs classes: Classes
      #: (Entry, Set[Atom], Classes) -> bool
      def answers?(entry, on, classes)
        mixins = @mixins or return true

        mixins.any? { |host, name| mixes?(host, name, entry, on, classes) } || on.any? { view?(_1, classes) } || @definitions.any? { defines?(_1, entry, on, classes) }
      end

      private

      # Whether a module with a method of the name goes into a class or module
      # in which Ruby looks on one of the receivers. A class that the booted
      # app lacks may stand below that of a receiver where a text says so,
      # and a module that it lacks may have any name.
      # @rbs host: String?
      # @rbs name: String?
      # @rbs entry: Entry
      # @rbs on: Set[Atom]
      # @rbs classes: Classes
      #: (String?, String?, Entry, Set[Atom], Classes) -> bool
      def mixes?(host, name, entry, on, classes)
        named = @named[classes] ||= classes.rows.keys.group_by { last(_1) }
        # A concern takes its class methods along, in a module of its own.
        modules = (named[name.to_s] || []).flat_map { [_1, "#{_1}::ClassMethods"] }
        return false unless modules.empty? || modules.any? { classes.answer(_1, false, entry.name) }
        return true if host.nil?

        named.key?(host) ? on.any? { |atom| line(atom, classes).any? { last(_1.delete_prefix("<").delete_suffix(">")) == host } } : @derived.include?(host)
      end

      # @rbs name: String
      #: (String) -> String
      def last(name) = name.split("::").last.to_s

      # Whether the value may be a view, as self in a helper is.
      # @rbs atom: Atom
      # @rbs classes: Classes
      #: (Atom, Classes) -> bool
      def view?(atom, classes)
        helpers = @helpers
        return false if atom.itself || helpers.nil?

        own = classes.ancestors(VIEW, false) - classes.ancestors("Object", false)
        helpers.include?(atom.name) || own.include?(atom.name) || line(atom, classes).include?(VIEW)
      end

      # Whether the definition may take the place of the method on one of the
      # receivers: on some object that the value may be, its owner stands in
      # the line in which Ruby looks. One that the booted app lacks counts as
      # in mixes?, and Redefined names no owner that may be another class.
      # @rbs definition: Redefined::Definition
      # @rbs entry: Entry
      # @rbs on: Set[Atom]
      # @rbs classes: Classes
      #: (Redefined::Definition, Entry, Set[Atom], Classes) -> bool
      def defines?(definition, entry, on, classes)
        names = definition.names
        return false if names && names.none? { _1 === entry.name.to_s }

        owners = definition.owners
        return true if owners.nil? || owners.empty?

        owners.any? do |owner|
          plain = owner.delete_prefix("::")
          marks = [(plain unless definition.singleton), ("<#{plain}>" unless definition.singleton == false)].compact
          next @derived.include?(last(plain)) unless classes.known?(plain)

          on.any? { |atom| marks.any? { line(atom, classes).include?(_1) } }
        end
      end

      # The classes and modules in which Ruby looks on any object that the
      # atom may be, a class's own methods in angle brackets.
      # @rbs atom: Atom
      # @rbs classes: Classes
      #: (Atom, Classes) -> Set[String]
      def line(atom, classes)
        @lines[[classes, atom]] ||= classes.of(atom).reduce(Set.new) { |all, (name, itself)| all.merge(classes.ancestors(name, itself)) }
      end
    end
  end
end
