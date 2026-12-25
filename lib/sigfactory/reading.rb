# frozen_string_literal: true
# rbs_inline: enabled

require_relative "reading/constants"
require_relative "reading/late"
require_relative "reading/premises"
require_relative "reading/reader"

module Sigfactory
  # Types read from the bodies that the booted app runs, its own and its
  # libraries', where no signature and no contract says what they give.
  # Reading::Reader is the way in; Workspace asks it once the rounds are done,
  # for what they left untyped. What the boot did not run is Redefined's and
  # ClosedWorld's to find, and Late says which methods it may replace.
  module Reading
    # Where Lookup's answers of the booted app lie. The number is their form's:
    # answers of another form are answers that are not there.
    LOOKUP = ".sigfactory/cache/lookup-5.json" #: String

    # The texts of one booted app, which readers with other signatures share.
    class Program
      # @rbs @classes: Classes
      # @rbs @sources: Sources
      # @rbs @writes: Writes
      # @rbs @constants: Constants
      # @rbs @withdrawn: Set[Symbol]

      # @rbs classes: Classes
      # @rbs own: Array[String] -- the app's texts, by their full paths
      # @rbs pages: Array[String] -- the code of its templates
      # @rbs withdrawn: Set[Symbol] -- the premises that do not hold in the app (Premises)
      #: (Classes, Array[String], Array[String], ?withdrawn: Set[Symbol]) -> void
      def initialize(classes, own, pages, withdrawn: Set.new)
        @withdrawn = withdrawn
        @classes = classes
        @sources = Sources.new
        @writes = Writes.new(classes, @sources, paths: (classes.loaded + own).uniq, own: own.to_set, pages: pages, withdrawn: withdrawn)
        @constants = Constants.new(classes, @sources, own: own.to_set, pages: pages)
      end

      # @rbs env: RBS::Environment
      # @rbs signatures: String -- the folder of the app's signatures
      # @rbs held: Set[[String, bool, Symbol]]
      # @rbs held_variables: Set[[String, Symbol]]
      # @rbs &replaced: (Entry, Set[Atom]) -> (:late | :signed)?
      #: (RBS::Environment, signatures: String, ?held: Set[[String, bool, Symbol]], ?held_variables: Set[[String, Symbol]]) { (Entry, Set[Atom]) -> (:late | :signed)? } -> Reader
      def reader(env, signatures:, held: Set.new, held_variables: Set.new, &replaced)
        Reader.new(@classes, Signed.new(@classes, env, own: signatures), @sources, @writes, @constants, held: held, held_variables: held_variables, withdrawn: @withdrawn, &replaced)
      end
    end

    # @rbs path: String -- the answers of the booted app (Lookup)
    # @rbs own: Array[String]
    # @rbs pages: Array[String]
    # @rbs withdrawn: Set[Symbol]
    #: (String, own: Array[String], ?pages: Array[String], ?withdrawn: Set[Symbol]) -> Program?
    def self.open(path, own:, pages: [], withdrawn: Set.new)
      return nil if withdrawn.intersect?(Premises::ALL)

      classes = Classes.load(path) or return nil
      Program.new(classes, own, pages, withdrawn: withdrawn)
    end
  end
end
