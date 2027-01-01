# frozen_string_literal: true
# rbs_inline: enabled

require "json"
require "set"
require_relative "values"

module Sigfactory
  module Reading
    # What the booted app answers of each class and module by name, as
    # Lookup wrote it: the ancestors of its objects and of itself, the place
    # of each method, and the constants that hold a class. It asks no Ruby and
    # reads no text.
    class Classes
      # One class or module. A name in angle brackets is a singleton class.
      # A method that the class takes away has nil for its place. A row of the
      # kind :single is the class of one object that answers otherwise than
      # the other objects of its class.
      Row = Data.define(
        :kind, #: Symbol
        :objects, #: Array[String]
        :itself, #: Array[String]
        :methods, #: Hash[Symbol, ([String, Integer, Symbol] | Integer)?]
        :own, #: Hash[Symbol, ([String, Integer, Symbol] | Integer)?]
        # The variables that attribute writers write, on the objects and on the module itself.
        :writers, #: Set[String]
        :own_writers #: Set[String]
      )

      # A value that may be of more classes than this names none that helps.
      MANY = 200 #: Integer

      # @rbs @rows: Hash[String, Row]
      # @rbs @constants: Set[String]
      # @rbs @later: Set[String]
      # @rbs @others: Set[String]
      # @rbs @values: Hash[String, [String, String, bool]]
      # @rbs @loaded: Array[String]
      # @rbs @compiled: Array[String]
      # @rbs @below: Hash[String, Array[String]]
      # @rbs @singles: Hash[String, Array[String]]
      # @rbs @extended: Hash[String, Array[String]]

      attr_reader :rows #: Hash[String, Row]
      # The file that wrote each constant that holds no class of its name, with
      # the class of its value, or the class or module that it is.
      attr_reader :values #: Hash[String, [String, String, bool]]
      attr_reader :loaded #: Array[String]
      attr_reader :compiled #: Array[String]

      # Nil where the file is not there or is none that this version writes.
      # @rbs path: String
      #: (String) -> Classes?
      def self.load(path)
        read = JSON.parse(File.read(path, encoding: "UTF-8"))
        places = ->(table) { table.to_h { |name, place| [name.to_sym, place.is_a?(Array) ? [place[0], place[1], place[2].to_sym] : place] } } #: ^(untyped) -> Hash[Symbol, untyped]
        rows = read.fetch("modules").transform_values do |row|
          Row.new(
            kind: if row.key?("of") then :single else row.fetch("class") ? :class : :module end, objects: row.fetch("objects"), itself: row.fetch("itself"),
            methods: places.call(row.fetch("methods")), own: places.call(row.fetch("own")), writers: row.fetch("writers").to_set, own_writers: row.fetch("own_writers").to_set
          )
        end
        new(rows, constants: read.fetch("constants").to_set, later: read.fetch("later").to_set, others: read.fetch("others").to_set, values: read.fetch("values"), loaded: read.fetch("loaded"), compiled: read.fetch("compiled"))
      rescue SystemCallError, JSON::ParserError, KeyError, NoMethodError
        nil
      end

      # @rbs rows: Hash[String, Row]
      # @rbs constants: Set[String]
      # @rbs later: Set[String] -- the constants that a line loads when it first names them
      # @rbs others: Set[String] -- the constants that hold no class of their name
      # @rbs values: Hash[String, [String, String, bool]] -- of those, by the name in full
      # @rbs loaded: Array[String]
      # @rbs compiled: Array[String] -- the compiled files of the libraries
      #: (Hash[String, Row], constants: Set[String], later: Set[String], others: Set[String], values: Hash[String, [String, String, bool]], loaded: Array[String], compiled: Array[String]) -> void
      def initialize(rows, constants:, later:, others:, values:, loaded:, compiled:)
        @rows = rows.dup
        @constants = constants
        @later = later
        @others = others
        @values = values
        @loaded = loaded
        @compiled = compiled
        @below = {}
        @singles = {}
        @extended = {}
        rows.each do |name, row|
          if row.kind == :single
            row.objects.each { (@singles[_1] ||= []) << name if _1 != name }
            next
          end
          row.objects.each { (@below[_1] ||= []) << name if _1 != name && row.kind == :class }
          row.itself.each { (@extended[_1] ||= []) << name if rows[_1]&.kind == :module }
        end
        lent.each do |name, row|
          @rows[name] = row
          row.objects.each { (@singles[_1] ||= []) << name if class?(_1) }
        end
      end

      # @rbs name: String
      #: (String) -> bool
      def known?(name) = @rows.key?(name)

      # @rbs name: String
      #: (String) -> bool
      def class?(name) = @rows[name]&.kind == :class

      # Whether the name stands for one object that answers otherwise than its
      # class does.
      # @rbs name: String
      #: (String) -> bool
      def single?(name) = @rows[name]&.kind == :single

      # @rbs name: String
      # @rbs itself: bool
      #: (String, bool) -> Array[String]
      def ancestors(name, itself) = (itself ? @rows[name]&.itself : @rows[name]&.objects) || []

      # Each class whose object the atom may be, with whether it is the class
      # itself: those below it too, and for a module each class that has it.
      # @rbs atom: Atom
      #: (Atom) -> Array[[String, bool]]
      def of(atom)
        return [] unless known?(atom.name)
        # One object may answer otherwise than its class, though new made it.
        singles = atom.itself ? [] : @singles.fetch(atom.name, []).map { [_1, false] } #: Array[[String, bool]]
        return [[atom.name, atom.itself], *singles] if atom.exact

        below = [atom.name, *@below.fetch(atom.name, [])].select { class?(_1) || atom.itself }
        found = [] #: Array[[String, bool]]
        below.each { found << [_1, atom.itself] }
        @extended.fetch(atom.name, []).each { found << [_1, true] } if !atom.itself && !class?(atom.name)
        found + singles
      end

      # The objects that a library may extend after the boot with a module that
      # is written inside their class and that no class and no object has yet,
      # as Capybara extends its driver with Driver::ChromeDriver once it knows
      # the browser. The name of such a module comes from a table or a setting,
      # so no text says which object gets it. Any other module that nothing has
      # stays with the premise on single objects.
      #: () -> Hash[String, Row]
      def lent
        held = Set.new #: Set[String]
        @rows.each_value do |row|
          held.merge(row.objects) unless row.kind == :module
          held.merge(row.itself)
        end
        @rows.each_with_object({}) do |(name, row), found| #$ Hash[String, Row]
          next if row.kind != :module || held.include?(name)

          inside = name.rpartition("::").first
          next if !class?(inside) || row.objects.none? { |owner| @rows[owner]&.methods&.any? { |method, _| answer(inside, false, method) } }

          found["#{name} on #{inside}"] = Row.new(kind: :single, objects: row.objects | ancestors(inside, false), itself: [], methods: {}, own: {}, writers: Set.new, own_writers: Set.new)
        end
      end
      private :lent

      # Whether an attribute writer of the class or module writes the
      # variable. A name in angle brackets is the module itself.
      # @rbs name: String
      # @rbs variable: Symbol
      #: (String, Symbol) -> bool
      def writer?(name, variable)
        row = @rows[name.delete_prefix("<").delete_suffix(">")] or return false
        (name.start_with?("<") ? row.own_writers : row.writers).include?(variable.to_s)
      end

      # What answers the name on the class, past `after` where super asks. Nil
      # where nothing does.
      # @rbs name: String
      # @rbs itself: bool
      # @rbs method: Symbol
      # @rbs after: String?
      #: (String, bool, Symbol, ?after: String?) -> Entry?
      def answer(name, itself, method, after: nil)
        line = ancestors(name, itself)
        line = line.drop_while { _1 != after }.drop(1) if after
        line.each do |owner|
          own = owner.start_with?("<")
          plain = own ? owner[1..-2].to_s : owner
          row = @rows[plain] or next
          table = own ? row.own : row.methods
          next unless table.key?(method)

          place = table[method]
          # Taken away with undef: Ruby looks no further.
          return place && Entry.new(owner: plain, itself: own, name: method, place: place)
        end
        nil
      end

      # Whether nothing but a method of these owners with no text answers the
      # name on the value.
      # @rbs value: Unknown | Set[Atom]
      # @rbs method: Symbol
      # @rbs owners: Array[String]
      #: (Unknown | Set[Atom], Symbol, Array[String]) -> bool
      def plainly?(value, method, owners)
        return false if value.is_a?(Unknown)

        value.all? do |atom|
          next false if Values::ROOTS.include?(atom.name) && !atom.exact

          known?(atom.name) && of(atom).all? do |name, itself|
            entry = answer(name, itself, method)
            entry && owners.include?(entry.owner) && entry.place == 0
          end
        end
      end

      # The name in full of the constant that a line in the nesting reads, or
      # why it is not known.
      # @rbs written: String
      # @rbs nesting: Array[String] -- innermost first, each as written
      #: (String, Array[String]) -> (String | Unknown)
      def constant(written, nesting)
        return written.delete_prefix("::") if written.start_with?("::")

        first, rest = written.split("::", 2)
        names = nesting.each_index.map { nesting[_1..].to_a.reverse.join("::").delete_prefix("::") }
        tries = names.map { "#{_1}::#{first}" }
        # The class it stands in has the constants of those above it.
        tries.concat(ancestors(names.first.to_s, false).drop(1).map { _1 == "Object" ? first.to_s : "#{_1}::#{first}" })
        tries << first.to_s
        path = tries.find { @constants.include?(_1) || @later.include?(_1) || @others.include?(_1) }
        return Values.unknown("constant #{written}") if path.nil?

        rest ? "#{path}::#{rest}" : path
      end

      # Whether the constant holds the class or module of that very name.
      # @rbs path: String
      #: (String) -> bool
      def holds?(path) = @constants.include?(path) && known?(path)

      # The class or module that a body opened in the nesting is of, nil where
      # the app holds none of the name.
      # @rbs written: String
      # @rbs nesting: Array[String]
      #: (String, Array[String]) -> String?
      def opened(written, nesting)
        (0..nesting.size).each do |skipped|
          name = [written, *nesting.drop(skipped)].reverse.join("::").delete_prefix("::")
          return name if known?(name)
        end
        nil
      end
    end
  end
end
