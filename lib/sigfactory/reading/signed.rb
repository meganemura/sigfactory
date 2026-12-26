# frozen_string_literal: true
# rbs_inline: enabled

require "rbs"
require "set"
require_relative "classes"
require_relative "values"

module Sigfactory
  module Reading
    # What signatures say, as the values of a reading. A signature of Ruby's
    # own stands for a method that has no text, and only where it is written
    # for the very class that answers. One that sigfactory wrote for the app
    # stands for a value that the texts do not settle. It reads RBS and no
    # Ruby.
    class Signed
      NUMBERS = %w[Integer Float Rational Complex BigDecimal].freeze #: Array[String]
      # The methods of numbers that ask an operand they do not know to
      # convert them (`coerce`), so its class settles what comes back.
      COERCING = %i[+ - * / % ** <=> < <= > >= div modulo fdiv quo divmod remainder pow & | ^ coerce].freeze #: Array[Symbol]
      # Kernel's methods that never come back. `sleep` with no argument does
      # when another thread wakes it, though RBS gives it `bot`.
      ENDS = %i[raise fail throw exit exit! abort].freeze #: Array[Symbol]
      # What RBS writes at a method that can give nil where its type has none,
      # as Module#name and Array#first can.
      GIVES_NIL = "implicitly-returns-nil" #: String
      # Two of these answer alike: RBS writes a method of all objects at one.
      EVERY = %w[Object Kernel BasicObject].freeze #: Array[String]
      # The folder of the signatures of Ruby's own classes.
      CORE = RBS::EnvironmentLoader::DEFAULT_CORE_ROOT.to_s #: String
      # What the signatures of a model add to one that has no row, whose
      # readers may give nil.
      UNSAVED = :_Unsaved #: Symbol
      # How many aliases of aliases are read.
      DEEP = 8 #: Integer

      # @rbs @classes: Classes
      # @rbs @env: RBS::Environment
      # @rbs @builder: RBS::DefinitionBuilder
      # @rbs @own: String
      # @rbs @definitions: Hash[[String, bool], RBS::Definition?]
      # @rbs @methods: Hash[[String, bool, Symbol], Array[RBS::MethodType]?]

      # @rbs classes: Classes
      # @rbs env: RBS::Environment
      # @rbs own: String -- the folder of the app's signatures
      #: (Classes, RBS::Environment, own: String) -> void
      def initialize(classes, env, own:)
        @classes = classes
        @env = env
        @builder = RBS::DefinitionBuilder.new(env: env)
        @own = own
        @definitions = {}
        @methods = {}
      end

      # What a method with no text gives, over every overload that the call
      # may take.
      # @rbs entry: Entry
      # @rbs on: Set[Atom]
      # @rbs given: Given?
      # @rbs block: Block | :any | nil
      #: (Entry, Set[Atom], Given?, (Block | :any)?) -> (Unknown | Set[Atom])
      def result(entry, on, given, block)
        overloads = overloads(entry)
        return Values.unknown("#{entry.owner}##{entry.name} has no signature") unless overloads
        return Values.unknown("#{entry.owner}##{entry.name} says nothing of its arguments") if overloads.any? { _1.type.is_a?(RBS::Types::UntypedFunction) }

        return Values.unknown("a <=> of the elements") if entry.owner == "Array" && entry.name == :<=>

        numbers = !entry.itself && NUMBERS.include?(entry.owner) && COERCING.include?(entry.name)
        return Values.unknown("a number and another operand") if numbers && !(given && given.positional.all? { number?(_1) })

        overloads = overloads.select(&:block) if block.is_a?(Block) && overloads.any?(&:block)
        out = nil #: (Unknown | Set[Atom])?
        overloads.each do |overload|
          function = overload.type
          next unless function.is_a?(RBS::Types::Function) && takes?(function, given)
          next if block.nil? && overload.block&.required
          next if numbers && given && !operands?(function, given.positional)
          return Values.unknown("#{entry.name} may come back") if function.return_type.is_a?(RBS::Types::Bases::Bottom) && !(entry.owner == "Kernel" && ENDS.include?(entry.name))

          value = value(function.return_type, on)
          return Values.unknown("#{entry.owner}##{entry.name}: #{value.why}") if value.is_a?(Unknown)

          out = out ? Values.join(out, value) : value
        end
        out || Values.unknown("no overload of #{entry.owner}##{entry.name} fits")
      end

      # @rbs function: RBS::Types::Function
      # @rbs given: Given?
      #: (RBS::Types::Function, Given?) -> bool
      def takes?(function, given)
        return true unless given

        size = given.positional.size
        least = function.required_positionals.size + function.trailing_positionals.size
        # Keywords may land in the last positional parameter.
        return false if size < least && given.keywords&.empty?

        !function.rest_positionals.nil? || size <= least + function.optional_positionals.size
      end
      private :takes?

      # @rbs value: Unknown | Set[Atom]
      #: (Unknown | Set[Atom]) -> bool
      def number?(value) = !value.is_a?(Unknown) && value.all? { Values.object_of?(_1, NUMBERS) }
      private :number?

      # Whether the operands may be ones that the overload is for.
      # @rbs function: RBS::Types::Function
      # @rbs values: Array[Unknown | Set[Atom]]
      #: (RBS::Types::Function, Array[Unknown | Set[Atom]]) -> bool
      def operands?(function, values)
        function.required_positionals.zip(values).all? do |parameter, value|
          type = parameter.type
          next true unless type.is_a?(RBS::Types::ClassInstance) && !value.nil? && !value.is_a?(Unknown)

          value.any? { @classes.ancestors(_1.name, false).include?(plain(type.name)) }
        end
      end
      private :operands?

      # Whether a method with no text runs its block with the self that the
      # block was written with, as far as its signature says.
      # @rbs entry: Entry
      #: (Entry) -> bool
      def keeps_self?(entry)
        overloads = overloads(entry)
        return false unless overloads&.any?(&:block)

        overloads.none? { _1.block&.self_type }
      end

      # What the app's signatures give for the name on every class of the
      # value, nil where one of them says nothing.
      # @rbs on: Set[Atom]
      # @rbs name: Symbol
      #: (Set[Atom], Symbol) -> Set[Atom]?
      def said(on, name)
        out = Values::NONE
        on.each do |atom|
          defs = definition(atom.name, atom.itself)&.methods&.[](name)&.defs
          return nil unless defs && defs.all? { own?(_1.member) }

          defs.each do |one|
            function = one.type.type
            return nil unless function.is_a?(RBS::Types::Function)

            value = value(function.return_type, Set[atom])
            return nil if value.is_a?(Unknown)

            out |= value
          end
        end
        out.freeze
      end

      # What the app's signatures say of a variable of every class, nil where
      # one of them says nothing.
      # @rbs classes: Array[[String, bool]]
      # @rbs name: Symbol
      #: (Array[[String, bool]], Symbol) -> Set[Atom]?
      def variable(classes, name)
        classes.reduce(Values::NONE) do |all, (owner, itself)|
          return nil if itself

          variable = definition(owner, false)&.instance_variables&.[](name) or return nil
          return nil unless own?(variable.source)

          value = value(variable.type, Set[Atom.new(itself: false, name: owner, exact: false)])
          return nil if value.is_a?(Unknown)

          (all | value).freeze
        end
      end

      # What the app's signature of a method says that a parameter holds, nil
      # where it says nothing.
      # @rbs entry: Entry
      # @rbs on: Set[Atom]
      # @rbs kind: Symbol
      # @rbs at: Integer | Symbol
      #: (Entry, Set[Atom], Symbol, Integer | Symbol) -> Set[Atom]?
      def parameter(entry, on, kind, at)
        defs = definition(entry.owner, entry.itself)&.methods&.[](entry.name)&.defs
        return nil unless defs && defs.size == 1 && own?(defs.fetch(0).member)

        function = defs.fetch(0).type.type
        return nil unless function.is_a?(RBS::Types::Function)

        found = if at.is_a?(Symbol)
          function.required_keywords[at] || function.optional_keywords[at]
        else
          (kind == :required ? function.required_positionals : function.optional_positionals)[at]
        end
        value = value(found.type, on) if found
        value unless value.is_a?(Unknown)
      end

      # What the app's signatures say of a constant of its own.
      # @rbs path: String
      #: (String) -> Set[Atom]?
      def constant(path)
        entry = @env.constant_decls[RBS::TypeName.parse("::#{path}")]
        return nil unless entry && own?(entry.decl)

        value = value(entry.decl.type, Values::NONE)
        value unless value.is_a?(Unknown)
      end

      # The type of a value as RBS writes it, nil where no signature says it:
      # a class that no signature declares is written as the nearest one above
      # it that one does.
      # @rbs value: Set[Atom]
      #: (Set[Atom]) -> String?
      def written(value)
        names = value.map { written_atom(_1) || (return nil) }.uniq
        return nil if names.empty?

        # A union says no more of a class than of the one above it.
        names = names.reject { |name| names.any? { _1 != name && above(name).include?(_1) } }

        both = %w[::TrueClass ::FalseClass]
        names = names - both + ["bool"] if (both - names).empty?
        # The checker takes no object of ::TrueClass for a bool, as it takes true.
        names = names.map { { "::TrueClass" => "true", "::FalseClass" => "false" }.fetch(_1, _1) }
        none = names.delete("::NilClass")
        return "nil" if names.empty?

        type = names.one? ? names.fetch(0) : "(#{names.sort.join(" | ")})"
        none ? "#{type}?" : type
      end

      # The classes above the one that a type names, with no type argument, as
      # the signatures say.
      # @rbs type: String
      #: (String) -> Array[String]
      def above(type)
        return [] unless type.match?(/\A::[\w:]+\z/)

        definition(type.delete_prefix("::"), false)&.ancestors&.ancestors.to_a.filter_map { _1.name.to_s if _1.is_a?(RBS::Definition::Ancestor::Instance) && _1.name.class? } - [type]
      end
      private :above

      # @rbs atom: Atom
      #: (Atom) -> String?
      def written_atom(atom)
        line = atom.itself ? [atom.name] : [atom.name, *@classes.ancestors(atom.name, false).drop_while { _1 != atom.name }.drop(1).select { @classes.class?(_1) }]
        name = line.find { !_1.start_with?("#", "<") && @env.module_name?(RBS::TypeName.parse("::#{_1}")) }
        return nil if name.nil? || EVERY.include?(name)
        return "singleton(::#{name})" if atom.itself

        size = @env.class_decls[RBS::TypeName.parse("::#{name}")]&.type_params&.size.to_i
        size.zero? ? "::#{name}" : "::#{name}[#{Array.new(size, "untyped").join(", ")}]"
      end
      private :written_atom

      # @rbs entry: Entry
      #: (Entry) -> Array[RBS::MethodType]?
      def overloads(entry)
        key = [entry.owner, entry.itself, entry.name] #: [String, bool, Symbol]
        return @methods[key] if @methods.key?(key)

        method = definition(entry.owner, entry.itself)&.methods&.[](entry.name)
        owner = method&.implemented_in&.then { plain(_1) }
        stands = owner && (owner == entry.owner || (EVERY.include?(owner) && (EVERY.include?(entry.owner) || (entry.place == 0 && core?(entry.owner)))))
        @methods[key] = if method && stands
          method.defs.map { |one| one.each_annotation.any? { _1.string == GIVES_NIL } ? or_nil(one.type) : one.type }
        end
      end
      private :overloads

      # Whether the class or module is Ruby's own. Its signature leaves out a
      # method of C that it writes over and that keeps what the signature of
      # Object says, as String#dup and Set#eql? do.
      # @rbs owner: String
      #: (String) -> bool
      def core?(owner)
        entry = @env.class_decls[RBS::TypeName.parse("::#{owner}")]
        !entry.nil? && entry.primary_decl.location&.buffer&.name.to_s.start_with?("#{CORE}/")
      end
      private :core?

      # @rbs type: RBS::MethodType
      #: (RBS::MethodType) -> RBS::MethodType
      def or_nil(type)
        function = type.type
        type.update(type: function.with_return_type(RBS::Types::Optional.new(type: function.return_type, location: nil)))
      end
      private :or_nil

      # @rbs name: String
      # @rbs itself: bool
      #: (String, bool) -> RBS::Definition?
      def definition(name, itself)
        key = [name, itself] #: [String, bool]
        return @definitions[key] if @definitions.key?(key)

        @definitions[key] = begin
          type = RBS::TypeName.parse("::#{name}")
          if name.start_with?("#", "<") || !@env.module_name?(type) then nil
          else itself ? @builder.build_singleton(type) : @builder.build_instance(type)
          end
        rescue RBS::BaseError
          nil
        end
      end
      private :definition

      # @rbs member: untyped
      #: (untyped) -> bool
      def own?(member)
        member = member.member if member.respond_to?(:member)
        member.respond_to?(:location) && member.location&.buffer&.name.to_s.start_with?("#{@own}/")
      end
      private :own?

      # @rbs name: RBS::TypeName
      #: (RBS::TypeName) -> String
      def plain(name) = name.to_s.delete_prefix("::")
      private :plain

      # @rbs type: untyped
      # @rbs on: Set[Atom]
      # @rbs depth: Integer
      #: (untyped, Set[Atom], ?Integer) -> (Unknown | Set[Atom])
      def value(type, on, depth = 0)
        return Values.unknown("a deep alias") if depth > DEEP

        case type
        when RBS::Types::Bases::Bool then Values::BOOL
        when RBS::Types::Bases::Nil then Values::NIL
        when RBS::Types::Bases::Bottom then Values::NONE
        when RBS::Types::Bases::Self then on
        when RBS::Types::Bases::Instance then on.map { _1.with(itself: false) }.to_set.freeze
        when RBS::Types::Optional then Values.join(Values::NIL, value(type.type, on, depth + 1))
        when RBS::Types::Intersection
          return Values.unknown("a record with no row") if type.types.any? { _1.is_a?(RBS::Types::Interface) && _1.name.name == UNSAVED }

          met(type.types.map { value(_1, on, depth + 1) })
        when RBS::Types::Union then joined(type.types.map { value(_1, on, depth + 1) })
        when RBS::Types::Literal
          case type.literal
          when true then Values::TRUE
          when false then Values::FALSE
          else Values.one(type.literal.class.name.to_s)
          end
        when RBS::Types::Tuple then Values.one("Array", exact: false)
        when RBS::Types::Record then Values.one("Hash", exact: false)
        when RBS::Types::Proc then Values.one("Proc", exact: false)
        when RBS::Types::ClassSingleton then named(plain(type.name), true)
        when RBS::Types::ClassInstance then named(plain(type.name), false)
        when RBS::Types::Alias then value(@builder.expand_alias2(type.name, type.args), on, depth + 1)
        else Values.unknown("#{type} in the signature")
        end
      rescue RBS::BaseError
        Values.unknown("an alias in the signature")
      end
      private :value

      # @rbs values: Array[Unknown | Set[Atom]]
      #: (Array[Unknown | Set[Atom]]) -> (Unknown | Set[Atom])
      def joined(values)
        out = Values::NONE #: Unknown | Set[Atom]
        values.each { out = Values.join(out, _1) }
        out
      end
      private :joined

      # A value of an intersection is of each part, so one part that names
      # classes says enough: an interface beside it only adds methods.
      # @rbs values: Array[Unknown | Set[Atom]]
      #: (Array[Unknown | Set[Atom]]) -> (Unknown | Set[Atom])
      def met(values) = values.find { !_1.is_a?(Unknown) } || values.first || Values.unknown("no part of an intersection")
      private :met

      # @rbs name: String
      # @rbs itself: bool
      #: (String, bool) -> (Unknown | Set[Atom])
      def named(name, itself)
        return Values.unknown("any object") if !itself && EVERY.include?(name)

        @classes.known?(name) ? Set[Atom.new(itself: itself, name: name, exact: false)].freeze : Values.unknown("no class #{name}")
      end
      private :named
    end
  end
end
