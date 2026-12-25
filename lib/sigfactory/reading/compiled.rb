# frozen_string_literal: true
# rbs_inline: enabled

require "set"
require_relative "classes"

module Sigfactory
  module Reading
    # What the compiled files of the libraries may do that no Ruby text shows:
    # write an instance variable, or build an object with no `initialize`. C
    # and Rust name a variable and a class by strings, which the compiled file
    # keeps, so this asks for the strings and never for the source, which a
    # gem built for a platform does not ship.
    #
    # A compiled file is taken to write on the classes of its own gem and on
    # those it names. Ruby's own classes made in Ruby's binary are Signed's:
    # their signatures come with Ruby.
    class Compiled
      # The functions of Ruby's API that write a variable, and the method.
      WRITES = /ivar_set|iv_set|instance_variable_set/n #: Regexp
      # The functions that make a name from a value, and a format that makes
      # one: a file that has one of these may write a variable that it does not spell.
      MAKES = /rb_(?:intern_str|intern3|to_id|check_id|to_symbol|str_intern|check_symbol)\b|@%/n #: Regexp
      # The functions that build an object without `initialize`, and the method.
      BUILDS = /rb_obj_alloc|rb_data_|rb_newobj|allocate/n #: Regexp
      # Rust keeps its strings with nothing between them, so there a name may
      # stand in the middle of a word.
      RUNS_ON = "RUST_BACKTRACE" #: String
      # The folder of a gem, as RubyGems and Bundler lay it out: a compiled
      # file may lie in a folder of extensions, under the same name.
      GEM = %r{.*/(?:gems|extensions/[^/]+/[^/]+)/([^/]+)/} #: Regexp

      # One compiled file: `root` names its gem with its version, nil where no
      # layout shows it. `words` is nil where they run on, with the whole text
      # beside it, or where no one can read the file.
      Library = Data.define(
        :root, #: String?
        :writes, #: bool
        :makes, #: bool
        :builds, #: bool
        :words, #: Set[String]?
        :text #: String?
      )

      # @rbs @classes: Classes
      # @rbs @libraries: Array[Library]?
      # @rbs @shared: Set[String]
      # @rbs @roots: Hash[String, Set[String]]
      # @rbs @reached: Hash[String, Array[Library]]

      # @rbs classes: Classes
      #: (Classes) -> void
      def initialize(classes)
        @classes = classes
        @libraries = nil
        # What every object or every class has: a library that adds a method to
        # one of these, or a module to it, does not own them all.
        @shared = classes.ancestors("Class", false).to_set
        @roots = {}
        @reached = {}
      end

      # Whether a compiled file may write the variable on an object with these
      # ancestors. A name in angle brackets is the class itself.
      # @rbs name: Symbol
      # @rbs line: Enumerable[String]
      #: (Symbol, Enumerable[String]) -> bool
      def writes?(name, line) = line.any? { |on| reaching(on).any? { _1.writes && (_1.makes || spells?(_1, name.to_s)) } }

      # Whether a compiled file may build an object of the class, or of one
      # above it, and so run no `initialize`.
      # @rbs name: String
      #: (String) -> bool
      def builds?(name) = @classes.ancestors(name, false).any? { |on| reaching(on).any?(&:builds) }

      private

      # The compiled files that may hold an object of the class: those of a
      # gem that defines a method of it, and those that spell its name.
      # @rbs name: String
      #: (String) -> Array[Library]
      def reaching(name)
        plain = name.delete_prefix("<").delete_suffix(">")
        @reached[plain] ||= if @shared.include?(plain)
          []
        else
          parts = plain.split("::")
          named = !plain.start_with?("#")
          libraries.select { |library| (library.root && roots(plain).include?(library.root)) || (named && parts.all? { spells?(library, _1) }) }
        end
      end

      # @rbs library: Library
      # @rbs word: String
      #: (Library, String) -> bool
      def spells?(library, word)
        words, text = library.words, library.text
        words ? words.include?(word) : text.nil? || text.include?(word.b)
      end

      # The gems whose text defines a method of the class.
      # @rbs name: String
      #: (String) -> Set[String]
      def roots(name)
        @roots[name] ||= begin
          tables = @classes.rows[name]&.then { [_1.methods, _1.own] }.to_a
          tables.flat_map(&:values).filter_map { |place| place[0][GEM, 1] if place.is_a?(Array) }.to_set
        end
      end

      #: () -> Array[Library]
      def libraries = @libraries ||= @classes.compiled.map { read(_1) }

      # @rbs path: String
      #: (String) -> Library
      def read(path)
        text = File.binread(path)
        runs_on = text.include?(RUNS_ON)
        words = text.scan(/@?[A-Za-z_]\w*/n).flatten.to_set unless runs_on
        Library.new(root: path[GEM, 1], writes: text.match?(WRITES), makes: text.match?(MAKES), builds: text.match?(BUILDS), words: words, text: (text if runs_on))
      rescue SystemCallError
        Library.new(root: path[GEM, 1], writes: true, makes: true, builds: true, words: nil, text: nil)
      end
    end
  end
end
