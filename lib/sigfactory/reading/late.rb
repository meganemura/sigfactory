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
      RELATION = "ActiveRecord::Relation" #: String
      # What an example group of RSpec's, and an example in one, are objects
      # of, beside the modules they mix in.
      GROUPED = %w[Object BasicObject Class Module].freeze #: Array[String]
      # How Rails names the module that it makes of an association's block.
      BLOCK = "AssociationExtension" #: String

      # @rbs @definitions: Array[Redefined::Definition]
      # @rbs @mixins: Array[[String?, String?]]?
      # @rbs @joined: Set[String]
      # @rbs @extending: Array[String?]
      # @rbs @helpers: Set[String]?
      # @rbs @beside: ^(String, String) -> bool
      # @rbs @named: Hash[Classes, Hash[String, Array[String]]]
      # @rbs @lines: Hash[[Classes, Atom], Array[Array[String]]]
      # @rbs @answered: Hash[Classes, Hash[[Entry, Set[Atom]], bool]]
      # @rbs @blocks: Hash[Classes, Array[String]]
      # @rbs @given: Hash[[Classes, String?, Symbol], bool]
      # @rbs @defining: Hash[Symbol, Array[Redefined::Definition]]
      # @rbs @lasts: Hash[String, String]

      # @rbs definitions: Array[Redefined::Definition] -- those that the boot did not run
      # @rbs mixins: Array[[String?, String?]]? -- each module mixed in later, after what it goes into, both by their last names (ClosedWorld.mixins_later), nil where it may be any, and nil for any at all
      # @rbs joined: Set[String] -- the last names of the classes that a text puts below another or mixes a module into
      # @rbs extending: Array[String?] -- the last names of the modules that the texts give to relations, nil for any
      # @rbs helpers: Set[String]? -- the app's helper modules where a view may get another helper later, nil where none does
      # @rbs beside: ^(String, String) -> bool -- whether a test, a script, or a page that holds the helper module may answer the name itself
      #: (Array[Redefined::Definition], mixins: Array[[String?, String?]]?, joined: Set[String], extending: Array[String?], helpers: Set[String]?, ?beside: ^(String, String) -> bool) -> void
      def initialize(definitions, mixins:, joined:, extending:, helpers:, beside: ->(_helper, _name) { false })
        @definitions = definitions
        @mixins = mixins
        @joined = joined
        @extending = extending
        @helpers = helpers
        @beside = beside
        @named = {}
        @lines = {}
        @answered = {}
        @blocks = {}
        @given = {}
        @defining = {}
        @lasts = {}
      end

      # Whether another method may answer in place of the entry on the value.
      # @rbs entry: Entry
      # @rbs on: Set[Atom]
      # @rbs classes: Classes
      #: (Entry, Set[Atom], Classes) -> bool
      def answers?(entry, on, classes)
        mixins = @mixins or return true

        # The bodies are read again until no value grows, and nothing that
        # this answers from changes between two readings.
        known = @answered[classes] ||= {}
        key = [entry, on] #: [Entry, Set[Atom]]
        known.fetch(key) { known[key] = ahead_later?(mixins, entry, on, classes) }
      end

      private

      # @rbs mixins: Array[[String?, String?]]
      # @rbs entry: Entry
      # @rbs on: Set[Atom]
      # @rbs classes: Classes
      #: (Array[[String?, String?]], Entry, Set[Atom], Classes) -> bool
      def ahead_later?(mixins, entry, on, classes)
        # An app has hundreds of mixins and definitions, so what each of them
        # is held against is worked out once.
        ahead = ahead(entry, on, classes)
        hosts = ahead.to_set { last(_1.delete_prefix("<").delete_suffix(">")) }
        mixins.any? { |host, name| mixes?(host, name, entry, on, classes, ahead, hosts) } || on.any? { view?(_1, classes) || (!_1.itself && @beside.call(_1.name, entry.name.to_s)) } || extends?(entry, on, classes) || defining(entry.name).any? { defines?(_1, classes, ahead) }
      end

      # Whether a module with a method of the name goes into a class or module
      # in which Ruby looks on one of the receivers before it is past the
      # entry: what a script includes at its top goes into Object, behind the
      # methods of every other class and of the classes themselves. A class that the booted
      # app lacks may stand below that of a receiver where a text says so,
      # and a module that it lacks may have any name.
      # @rbs host: String?
      # @rbs name: String?
      # @rbs entry: Entry
      # @rbs on: Set[Atom]
      # @rbs classes: Classes
      # @rbs ahead: Set[String]
      # @rbs hosts: Set[String] -- the last names of those ahead
      #: (String?, String?, Entry, Set[Atom], Classes, Set[String], Set[String]) -> bool
      def mixes?(host, name, entry, on, classes, ahead, hosts)
        return false unless gives?(name, entry, classes)
        return true if host.nil?
        return on.any? { group?(_1, classes) } if host == ClosedWorld::GROUPS

        # Object's own methods stand before those of what it includes.
        return false if host == "Object" && entry.owner == host && !entry.itself

        named(classes).key?(host) ? (host == "Object" ? ahead : hosts).include?(host) : @joined.include?(host)
      end

      # Whether the value may be an example group of RSpec's or an example in
      # one: a group is a class that RSpec makes, below no class of the
      # booted app but the ones above every object, and it may mix in any
      # module.
      # @rbs atom: Atom
      # @rbs classes: Classes
      #: (Atom, Classes) -> bool
      def group?(atom, classes) = !atom.itself && !atom.exact && (GROUPED.include?(atom.name) || !classes.class?(atom.name))

      # Whether a module that a scope or an association gives its relations
      # answers the name: it goes on the object, ahead of every class.
      # @rbs entry: Entry
      # @rbs on: Set[Atom]
      # @rbs classes: Classes
      #: (Entry, Set[Atom], Classes) -> bool
      def extends?(entry, on, classes)
        return false unless on.any? { |atom| lines(atom, classes).any? { _1.include?(RELATION) } }

        @extending.any? { gives?(_1, entry, classes) } || (@blocks[classes] ||= classes.rows.keys.select { _1.end_with?(BLOCK) }).any? { classes.answer(_1, false, entry.name) }
      end

      # Whether the module may have a method of the entry's name.
      # @rbs name: String?
      # @rbs entry: Entry
      # @rbs classes: Classes
      #: (String?, Entry, Classes) -> bool
      def gives?(name, entry, classes)
        key = [classes, name, entry.name] #: [Classes, String?, Symbol]
        @given.fetch(key) do
          # A concern takes its class methods along, in a module of its own.
          modules = (named(classes)[name.to_s] || []).flat_map { [_1, "#{_1}::ClassMethods"] }
          @given[key] = modules.empty? || modules.any? { classes.answer(_1, false, entry.name) }
        end
      end

      # The classes and modules of the booted app by their last names.
      # @rbs classes: Classes
      #: (Classes) -> Hash[String, Array[String]]
      def named(classes) = @named[classes] ||= classes.rows.keys.group_by { last(_1) }

      # @rbs name: String
      #: (String) -> String
      def last(name) = @lasts[name] ||= name.split("::").last.to_s

      # Whether the value may be a view, as self in a helper is.
      # @rbs atom: Atom
      # @rbs classes: Classes
      #: (Atom, Classes) -> bool
      def view?(atom, classes)
        helpers = @helpers
        return false if atom.itself || helpers.nil?

        own = classes.ancestors(VIEW, false) - classes.ancestors("Object", false)
        helpers.include?(atom.name) || own.include?(atom.name) || lines(atom, classes).any? { _1.include?(VIEW) }
      end

      # Whether the definition may take the place of the method on one of the
      # receivers: on some object that the value may be, its owner stands in
      # the line in which Ruby looks, no later than the entry. One that the booted app lacks counts as
      # in mixes?, and Redefined names no owner that may be another class.
      # @rbs definition: Redefined::Definition -- one of `defining`
      # @rbs classes: Classes
      # @rbs ahead: Set[String]
      #: (Redefined::Definition, Classes, Set[String]) -> bool
      def defines?(definition, classes, ahead)
        owners = definition.owners
        return true if owners.nil? || owners.empty?

        owners.any? do |owner|
          plain = owner.delete_prefix("::")
          marks = [(plain unless definition.singleton), ("<#{plain}>" unless definition.singleton == false)].compact
          next @joined.include?(last(plain)) unless classes.known?(plain)

          marks.any? { ahead.include?(_1) }
        end
      end

      # The definitions that may be of the name.
      # @rbs name: Symbol
      #: (Symbol) -> Array[Redefined::Definition]
      def defining(name)
        @defining[name] ||= @definitions.select { |definition| (names = definition.names).nil? || names.any? { _1 === name.to_s } }
      end

      # The classes and modules in which Ruby looks on one of the receivers up
      # to the entry, that of the entry included.
      # @rbs entry: Entry
      # @rbs on: Set[Atom]
      # @rbs classes: Classes
      #: (Entry, Set[Atom], Classes) -> Set[String]
      def ahead(entry, on, classes)
        own = entry.itself ? "<#{entry.owner}>" : entry.owner
        found = Set.new #: Set[String]
        on.each do |atom|
          lines(atom, classes).each do |line|
            line.each do |mark|
              found << mark
              break if mark == own
            end
          end
        end
        found
      end

      # The classes and modules in which Ruby looks, in its order, on each
      # object that the atom may be, a class's own methods in angle brackets.
      # @rbs atom: Atom
      # @rbs classes: Classes
      #: (Atom, Classes) -> Array[Array[String]]
      def lines(atom, classes) = @lines[[classes, atom]] ||= classes.of(atom).map { |name, itself| classes.ancestors(name, itself) }.uniq
    end
  end
end
