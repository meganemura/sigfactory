# frozen_string_literal: true
# rbs_inline: enabled

require_relative "reading/reader"

module Sigfactory
  # Types read from the bodies that the booted app runs, its own and its
  # libraries', where no signature and no contract says what they give.
  # Reading::Reader is the way in; Workspace asks it once the rounds are done,
  # for what they left untyped. A definition that the boot did not run is
  # Redefined's to find, and `answers?` says which methods it may replace.
  module Reading
    # Where Lookup's answers of the booted app lie. The number is their form's:
    # answers of another form are answers that are not there.
    LOOKUP = ".sigfactory/cache/lookup-1.json" #: String

    # The texts of one booted app, which readers with other signatures share.
    class Program
      # @rbs @classes: Classes
      # @rbs @sources: Sources
      # @rbs @writes: Writes

      # @rbs classes: Classes
      # @rbs own: Array[String] -- the app's texts, by their full paths
      # @rbs pages: Array[String] -- the code of its templates
      #: (Classes, Array[String], Array[String]) -> void
      def initialize(classes, own, pages)
        @classes = classes
        @sources = Sources.new
        @writes = Writes.new(classes, @sources, paths: (classes.loaded + own).uniq, own: own.to_set, pages: pages)
      end

      # @rbs env: RBS::Environment
      # @rbs signatures: String -- the folder of the app's signatures
      # @rbs held: Set[[String, bool, Symbol]]
      # @rbs held_variables: Set[[String, Symbol]]
      # @rbs &replaced: (Entry) -> bool
      #: (RBS::Environment, signatures: String, ?held: Set[[String, bool, Symbol]], ?held_variables: Set[[String, Symbol]]) { (Entry) -> bool } -> Reader
      def reader(env, signatures:, held: Set.new, held_variables: Set.new, &replaced)
        Reader.new(@classes, Signed.new(@classes, env, own: signatures), @sources, @writes, held: held, held_variables: held_variables, &replaced)
      end
    end

    # @rbs path: String -- the answers of the booted app (Lookup)
    # @rbs own: Array[String]
    # @rbs pages: Array[String]
    #: (String, own: Array[String], ?pages: Array[String]) -> Program?
    def self.open(path, own:, pages: [])
      classes = Classes.load(path) or return nil
      Program.new(classes, own, pages)
    end

    # Whether a definition that the boot did not run may take the place of
    # the method, on an object of its class or of one below.
    # @rbs definition: Redefined::Definition
    # @rbs entry: Entry
    # @rbs classes: Classes
    #: (Redefined::Definition, Entry, Classes) -> bool
    def self.answers?(definition, entry, classes)
      names = definition.names
      return false if names && names.none? { _1 === entry.name.to_s }
      return false if !definition.singleton.nil? && definition.singleton != entry.itself

      owners = definition.owners
      return true if owners.nil? || owners.empty?

      owners.any? do |owner|
        plain = owner.delete_prefix("::")
        !classes.known?(plain) || plain == entry.owner || classes.ancestors(plain, false).include?(entry.owner) || classes.ancestors(entry.owner, false).include?(plain)
      end
    end
  end
end
