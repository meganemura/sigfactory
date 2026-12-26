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

      # The bytes of a word, of a number, and the one a variable starts with.
      WORD = [*"a".."z", *"A".."Z", *"0".."9", "_"].to_set(&:ord) #: Set[Integer?]
      DIGITS = (48..57) #: Range[Integer]
      AT = 64 #: Integer

      # One compiled file: `root` names its gem with its version, nil where no
      # layout shows it. `text` is nil where no one can read the file. `words`
      # keeps which names were asked for and whether the text spells them.
      Library = Data.define(
        :root, #: String?
        :writes, #: bool
        :makes, #: bool
        :builds, #: bool
        :runs_on, #: bool
        :words, #: Hash[String, bool]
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
        text = library.text or return true
        library.words.fetch(word) { library.words[word] = library.runs_on ? text.include?(word.b) : apart?(text, word.b) }
      end

      # Whether the name stands in the text as a word of its own. Taking every
      # word out of the files once was refused: they hold some 330,000, which
      # took over two seconds of each run, and an app asks for about a hundred.
      # A pattern with what may stand around the name took longer still. A
      # digit starts no word, so what stands behind one is a word, unless the
      # digit ends another.
      # @rbs text: String
      # @rbs word: String
      #: (String, String) -> bool
      def apart?(text, word)
        from = 0
        while (at = text.index(word, from))
          from = at + 1
          next if WORD.include?(text.getbyte(at + word.bytesize))
          return true if word.start_with?("@")

          front = at - 1
          front -= 1 while front >= 0 && DIGITS.include?(text.getbyte(front))
          next if front >= 0 && WORD.include?(text.getbyte(front))
          return true if front < at - 1 || front.negative? || text.getbyte(front) != AT
        end
        false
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
      def libraries = @libraries ||= @classes.compiled.map { read(_1) }.select { _1.writes || _1.builds }

      # @rbs path: String
      #: (String) -> Library
      def read(path)
        text = File.binread(path)
        writes = text.match?(WRITES)
        builds = text.match?(BUILDS)
        makes = writes && text.match?(MAKES)
        runs_on = (writes || builds) && text.include?(RUNS_ON)
        # apart? only distinguishes WORD bytes, AT, and everything else, so
        # collapsing non-word runs to a single NUL shrinks the binary without
        # changing any boundary check.
        text.tr_s!("^0-9@A-Z_a-z", "\0") if (writes || builds) && !runs_on
        Library.new(root: path[GEM, 1], writes:, makes:, builds:, runs_on:, words: {}, text: text)
      rescue SystemCallError
        Library.new(root: path[GEM, 1], writes: true, makes: true, builds: true, runs_on: false, words: {}, text: nil)
      end
    end
  end
end
