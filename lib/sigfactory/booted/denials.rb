# frozen_string_literal: true
# rbs_inline: enabled

module Sigfactory
  module Reflect
    # Runs inside the app: every method that an object of each of the app's
    # classes and modules answers, and that the class itself answers, and
    # which of the constants no signature declares are nowhere in the
    # process. A check asks it before it calls a missing method certain,
    # since a signature can leave out what the process has: a method that a
    # library adds in a load hook, one on a module that extends one object, a
    # private one of Net::HTTP.
    #
    # It says what a class answers and never what it lacks: whatever the
    # reading misses makes a finding less certain, never more. It knows
    # nothing of the checker or its findings.
    module Denials
      # The classes above whose method_missing the names here still settle:
      # Ruby's own raises, and Active Record's finds the attribute methods,
      # which it defines before the names are read, and `find_by_note`, which
      # the reader leaves open by its name (Confirmed).
      SETTLED = %w[BasicObject Object Kernel ActiveModel::AttributeMethods ActiveRecord::AttributeMethods ActiveRecord::DynamicMatchers].freeze #: Array[String]
      MIGRATION = "ActiveRecord::Migration" #: String
      # Rails draws the routes at the first call of a helper, in the
      # method_missing of a module with no name. The reader leaves names that
      # end as a helper's do open too.
      LAZY_ROUTES = "/rails/engine/lazy_route_set.rb" #: String

      # `methods` holds the names of each owner once, since most classes
      # share theirs, and `types` the owners of each class by their index:
      # those of its objects, then its own. nil stands where a
      # method_missing may answer any name. No class has a row where a gem of
      # the app is not in this process, since it may add methods to any.
      # @rbs own: Array[String]
      #: (Array[String]) -> { methods: Array[Array[String]], types: Hash[String, [Array[Integer]?, Array[Integer]?]] }
      def self.answered(own)
        return { methods: [], types: {} } if gem_left_out?

        table = Owners.new
        asked = own.filter_map { |name| (mod = resolve(name)) && [mod, name] }.to_h.compare_by_identity #: Hash[untyped, String]
        asked[resolve(MIGRATION)] = MIGRATION if resolve(MIGRATION)
        asked.each_key { attribute_methods(_1) }
        objects = {} #: Hash[untyped, Hash[untyped, bool]]
        selves = {} #: Hash[untyped, Hash[untyped, bool]]
        [objects, selves].each(&:compare_by_identity)
        asked.each_key { selves[_1] = above(Reflect.ask(_1, :singleton_class)) }
        # An object can have a method of its own, and a class below the one
        # that the checker names can too, so each class of the process, the
        # one of a single object among them, counts for all that it stands
        # below.
        Reflect.modules.each do |mod|
          chain = Reflect.ancestors_of(mod)
          chain.each do |one|
            next unless asked.key?(one)

            objects[one] ||= above(one)
            chain.each { |each| objects.fetch(one)[each] = true }
            # A class of one object has no classes below it to ask.
            next if !(Class === mod) || Reflect.ask(mod, :singleton_class?) || !(Class === one)

            above(Reflect.ask(mod, :singleton_class)).each_key { |each| selves.fetch(one)[each] = true }
          end
        end
        types = asked.to_h do |mod, name|
          found = [objects[mod] || above(mod), selves.fetch(mod)].map { |owners| table.of(owners.keys, connection: name == MIGRATION) }
          [name, [found.first, found.last]] #: [String, [Array[Integer]?, Array[Integer]?]]
        end
        # In the order of the names, since the order the process holds its
        # classes in changes from boot to boot, and the facts may not.
        methods = table.methods.uniq.sort
        at = methods.each_with_index.to_h
        places = ->(found) { found&.map { at.fetch(table.methods.fetch(_1)) }&.uniq&.sort } #: ^(Array[Integer]?) -> Array[Integer]?
        { methods: methods, types: types.transform_values { |object, own| [places.call(object), places.call(own)] } }
      end

      # The names that no module of the process holds as a constant and no
      # file of the bundle or of Ruby writes one of: a gem can wait to be
      # required. None where a gem of the app is not in this process, since no
      # text here shows what it holds.
      # @rbs names: Array[String]
      # @rbs files: Array[String]
      #: (Array[String], Array[String]) -> Array[String]
      def self.absent(names, files)
        left = names.grep(/\A[A-Z]\w*\z/).uniq
        return left if left.empty?
        return [] if gem_left_out?

        held = Reflect.modules.flat_map { Reflect.ask(_1, :constants, false) }.to_set(&:to_s)
        left = left.reject { held.include?(_1) }
        files.each do |file|
          break if left.empty?

          any = Regexp.union(left)
          text = File.binread(file)
          next unless text.match?(any)

          text.scan(/(?:\b(?:class|module)\s+(?:\w+::)*|\bautoload[\s(]+[:"']|\bconst_set[\s(]+[:"'])(#{any})\b|\b(#{any})\s*(?:\|\|)?=(?![=~>])/n) { left -= [$1, $2] }
        rescue SystemCallError
          next
        end
        left.sort
      end

      # Whether the Gemfile names a gem for this platform that the bundle here
      # was set up without, as it often is without the group production.
      #: () -> bool
      def self.gem_left_out?
        return true unless defined?(Bundler)

        Bundler.definition.dependencies.any? { |gem| gem.should_include? && !Gem.loaded_specs.key?(gem.name) }
      end

      # @rbs name: String
      #: (String) -> untyped
      def self.resolve(name)
        found = Object.const_get(name)
        found if Reflect.module?(found)
      rescue NameError, LoadError
        nil
      end

      # @rbs mod: untyped
      #: (untyped) -> Hash[untyped, bool]
      def self.above(mod) = Reflect.ancestors_of(mod).to_h { [_1, true] }.compare_by_identity

      # Active Record defines the readers and writers of the columns with the
      # first record.
      # @rbs mod: untyped
      #: (untyped) -> void
      def self.attribute_methods(mod)
        return unless Class === mod && defined?(ActiveRecord::Base) && Reflect.ask(mod, :<=, ActiveRecord::Base) && Reflect.tabled?(mod)

        (_ = mod).define_attribute_methods
      rescue StandardError
        nil
      end

      # Each owner's names, kept once.
      class Owners
        # @rbs @at: Hash[untyped, Integer]

        attr_reader :methods #: Array[Array[String]]

        #: () -> void
        def initialize
          @methods = [] #: Array[Array[String]]
          @at = {} #: Hash[untyped, Integer]
          @at.compare_by_identity
        end

        # The places of the owners' names, nil where one answers any name.
        # @rbs owners: Array[untyped]
        # @rbs connection: bool
        #: (Array[untyped], connection: bool) -> Array[Integer]?
        def of(owners, connection:)
          # A migration hands each name it does not know to the connection.
          owners += adapters if connection
          return nil if owners.any? { open?(_1, connection:) }

          owners.map { place(_1) }.uniq.sort
        rescue StandardError, ScriptError
          nil
        end

        private

        #: () -> Array[untyped]
        def adapters
          base = Object.const_get("ActiveRecord::Base") #: untyped
          found = base.configurations.configurations.map(&:adapter_class) #: Array[untyped]
          raise NameError, "no database" if found.empty?

          found.uniq.flat_map { Reflect.ancestors_of(_1) }.uniq
        end

        # @rbs owner: untyped
        # @rbs connection: bool
        #: (untyped, connection: bool) -> bool
        def open?(owner, connection:)
          return false unless names(owner).include?("method_missing")

          return false if Reflect.ask(owner, :instance_method, :method_missing).source_location&.first.to_s.end_with?(LAZY_ROUTES)

          name = Namespaces::MODULE_NAME.bind_call(owner)
          !SETTLED.include?(name) && !(connection && (name == MIGRATION || Reflect.same?(owner, Reflect.ask(Object.const_get(MIGRATION), :singleton_class))))
        rescue NameError
          true
        end

        # @rbs owner: untyped
        #: (untyped) -> Integer
        def place(owner)
          @at[owner] ||= begin
            @methods << names(owner)
            @methods.size - 1
          end
        end

        # @rbs owner: untyped
        #: (untyped) -> Array[String]
        def names(owner)
          (Reflect.ask(owner, :instance_methods, false) + Reflect.ask(owner, :private_instance_methods, false)).map(&:to_s).uniq.sort
        end
      end
    end
  end
end
