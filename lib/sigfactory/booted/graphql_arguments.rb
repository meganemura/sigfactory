# frozen_string_literal: true
# rbs_inline: enabled

module Sigfactory
  # Reads what each argument of a GraphQL resolver or input object gives in
  # the booted app, for graphql-ruby. It runs inside the app, beside
  # Reflect. It asks the classes and the schemas and never the text, and it
  # writes no signature: what the texts do to an argument later, and who
  # else calls a resolver, is for Workspace to find (GraphqlUses).
  #
  # Only a resolver's `resolve` is read here, and the readers of an input
  # object. The method of a field with no resolver has names that other
  # code shares, and only the checker can say whose a call of one is.
  module GraphqlArguments
    MODULE_NAME = Module.instance_method(:name) #: UnboundMethod

    # What the cast of each of graphql-ruby's own scalars gives, by exact
    # name. BigInt and JSON give more than one class. An ID gives a String,
    # which apps hand to integer keys (`Order.where(coupon_id: id)`), and
    # Active Record casts it, so its type would refuse right code.
    GIVES = {
      "GraphQL::Types::Boolean" => "bool",
      "GraphQL::Types::Float" => "::Float",
      "GraphQL::Types::ISO8601Date" => "::Date",
      "GraphQL::Types::ISO8601DateTime" => "::Time",
      "GraphQL::Types::Int" => "::Integer",
      "GraphQL::Types::String" => "::String"
    }.freeze #: Hash[String, String]

    ID = "GraphQL::Types::ID" #: String

    # The most values of an enum that are written out: the checker compares
    # each with each.
    WRITTEN_OUT = 50 #: Integer

    # The class of a plain value, as an enum's value or a cast default.
    VALUES = {
      "Integer" => "::Integer", "Float" => "::Float", "String" => "::String", "Symbol" => "::Symbol",
      "TrueClass" => "bool", "FalseClass" => "bool", "Date" => "::Date", "Time" => "::Time"
    }.freeze #: Hash[String, String]

    # The methods of graphql-ruby that a class of the app may answer itself
    # with the arguments still what the cast gave. Any other one takes the
    # types away, so a method that graphql-ruby adds is asked too.
    DECLARING = %i[
      initialize inherited visible? authorized? accessible? description comment deprecation_reason graphql_name default_graphql_name name
      argument field value type null extras complexity argument_class field_class object_class payload_type enum_value_class input_object_class mutation
    ].freeze #: Array[Symbol]
    # The ones a resolver writes for the field's logic.
    LOGIC = %i[resolve ready? unauthorized_object subscribe update].freeze #: Array[Symbol]
    # The reads of a whole input object, which its readers do not call.
    READING = %i[to_h to_hash key? keys values each map any? empty?].freeze #: Array[Symbol]

    # Ruby's own methods that graphql-ruby calls on the way.
    RUBY = %i[new allocate class dup freeze is_a? nil? public_send send respond_to? respond_to_missing? method_missing].freeze #: Array[Symbol]

    # The field extensions that pass the arguments on.
    EXTENSIONS = %w[GraphQL::Schema::Field::ConnectionExtension GraphQL::Schema::Field::ScopeExtension GraphQL::Subscriptions::DefaultSubscriptionResolveExtension].freeze #: Array[String]

    # What each argument gives, nil where the app holds no schema. A type
    # goes with whether a nil is among its values: the text may still turn
    # the validation off, which lets a nil in anywhere.
    #: () -> Hash[Symbol, untyped]?
    def self.read
      return nil unless defined?(::GraphQL::Schema)

      schemas = descendants(::GraphQL::Schema)
      return nil if schemas.empty?

      reading = Reading.new
      declaring = [::GraphQL::Schema::Argument, ::GraphQL::Schema::Field, ::GraphQL::Schema::EnumValue].flat_map { [_1, *descendants(_1)] }
      members = [::GraphQL::Schema::Resolver, ::GraphQL::Schema::InputObject, ::GraphQL::Schema::Enum, ::GraphQL::Schema::Object].flat_map { [_1, *descendants(_1)] }
      family = [::GraphQL::Schema, *schemas, *declaring, *members].flat_map { _1.ancestors - Object.ancestors }
      { broken: schemas.filter_map { unread(_1, reading.hiding) }.first, unchecked: schemas.filter_map { unchecked(_1) }.first,
        schemas: named([::GraphQL::Schema, *schemas]), family: named(family), declaring: named(declaring),
        arguments: reading.resolvers, readers: reading.inputs }
    end

    # @rbs mods: Array[Module]
    #: (Array[Module]) -> Array[String]
    def self.named(mods) = mods.filter_map { name(_1) }.uniq.sort

    # Why no argument of a schema's fields has a type, nil where they can.
    # @rbs schema: untyped
    # @rbs hiding: bool
    #: (untyped, bool) -> String?
    def self.unread(schema, hiding)
      said = name(schema) || "a schema with no name"
      return "#{said} runs its queries with GraphQL::Execution::Next" if schema.respond_to?(:execute_next) || schema.respond_to?(:multiplex_next)
      return "#{said} defines type_error, whose value may become the argument" unless library?(schema.method(:type_error))

      caught = handled(schema)
      named = caught.find { !elsewhere?(_1) }
      return "#{said} rescues #{name(named) || "a class with no name"}, which a body on the way may raise, and what the handler gives may become the argument" if named
      return "#{said} rescues errors, and a visible? of the app's own, which runs on the way, may raise one" if hiding && caught.any?

      own = overridden(schema.singleton_class, ::GraphQL::Schema.singleton_class, SCHEMA)
      own && "#{said} defines #{own}, which graphql-ruby calls on the way to the method"
    end

    # The classes that a schema has a handler for, its superclass's too.
    # @rbs schema: untyped
    #: (untyped) -> Array[untyped]
    def self.handled(schema)
      waiting = schema.ancestors.select { _1.is_a?(Class) && _1.respond_to?(:error_handlers) }.map { _1.error_handlers[:subclass_handlers] }
      found = [] #: Array[untyped]
      while (level = waiting.pop)
        level.each do |klass, entry|
          found << klass if entry[:handler]
          waiting << entry[:subclass_handlers]
        end
      end
      found.uniq
    end

    # Whether an error is of a class that neither Ruby nor graphql-ruby
    # raises: the app or another gem defines it, and none of their bodies
    # runs between the query and the method.
    # @rbs error: untyped
    #: (untyped) -> bool
    def self.elsewhere?(error)
      return false unless error.is_a?(Class) && !gem_module?(error) && (given = name(error))

      file, = Object.const_source_location(given)
      return false if file.nil? || %w[rubylibdir rubyarchdir].any? { file.start_with?("#{RbConfig::CONFIG.fetch(_1)}/") }

      # The libraries that Ruby ships as gems, such as json and timeout.
      shipped = Gem::Specification.default_stubs.map(&:name)
      Gem.loaded_specs.none? { |gem, spec| shipped.include?(gem) && file.start_with?("#{spec.full_gem_path}/") }
    end

    # Whether a file outside graphql-ruby gives the method to a class or to
    # anything it inherits.
    # @rbs mod: untyped
    # @rbs name: Symbol
    #: (untyped, Symbol) -> bool
    def self.own?(mod, name) = mod.ancestors.any? { |one| one.method_defined?(name, false) && !library?(one.instance_method(name)) }

    # The methods of a query that say whether it is validated.
    QUERYING = %i[initialize validate validate= static_validator valid? static_errors document prepare_ast with_prepared_ast].freeze #: Array[Symbol]

    # What a schema of the app may define itself. Each of these answers for
    # an object, a type, or an error, and none is handed the arguments.
    SCHEMA = (DECLARING + %i[
      resolve_type object_from_id id_from_object unauthorized_object unauthorized_field type_error query_stack_error parse_error rescue_from use
      type_from_ast types get_type query subscription orphan_types max_depth max_complexity default_max_page_size validate_max_errors static_validator
      execute multiplex context_class
    ]).freeze #: Array[Symbol]

    # Why a schema may run a query that does not match it, nil where it
    # refuses each.
    # @rbs schema: untyped
    #: (untyped) -> String?
    def self.unchecked(schema)
      said = name(schema) || "a schema with no name"
      validator = schema.static_validator
      full = validator.instance_of?(::GraphQL::StaticValidation::Validator) && validator.singleton_methods.empty? &&
        validator.instance_variable_get(:@rules) == ::GraphQL::StaticValidation::ALL_RULES
      return "#{said} validates a query with rules of its own" unless full

      room = schema.validate_max_errors
      return "#{said} keeps no error of a validation" unless room.nil? || (room.is_a?(Integer) && room.positive?)

      # Where the setting is not false, a fragment before the operation may
      # use a variable of another type, and its cast gives nil.
      loose = schema.respond_to?(:allow_legacy_invalid_variable_usages) && schema.allow_legacy_invalid_variable_usages != false
      return "#{said} does not set allow_legacy_invalid_variable_usages to false, so it takes a variable of another type" if loose

      # graphql-ruby makes the trace class of a schema itself, and mixes the
      # app's modules into it.
      traces = [::GraphQL::Tracing::Trace, *below(::GraphQL::Tracing::Trace)]
      trace = traces.find { !library?(_1.instance_method(:validate)) }
      return "#{name(trace) || "a trace with no name"} answers validate itself" if trace

      # Forwardable, and not a file of the gem, makes some of its methods.
      query = ::GraphQL::Query
      asked = query.instance_methods - Object.instance_methods + query.private_instance_methods(false) + [:initialize]
      changed = below(query).find { |one| (one.ancestors - query.ancestors).any? { |mod| asked.any? { mod.method_defined?(_1, false) || mod.private_method_defined?(_1, false) } } }
      changed ||= query if QUERYING.any? { !library?(query.instance_method(_1)) }
      return "#{name(changed) || "a query with no name"} defines a method of a query itself" if changed

      own = %i[execute multiplex].find { !library?(schema.method(_1)) }
      own && "#{said} defines #{own}, which may turn the validation off"
    end

    # @rbs method: Method | UnboundMethod
    #: (Method | UnboundMethod) -> bool
    def self.library?(method)
      # Up to 2.6.16 the gem writes `alias :unwrap :itself`, and Ruby's own
      # `itself` has no file to ask.
      return true if method.name == :unwrap && method.original_name == :itself && method.source_location.nil? && name(method.owner) == "GraphQL::Schema::Member::BaseDSLMethods"

      file = method.source_location&.first
      !file.nil? && file.start_with?("#{Gem.loaded_specs.fetch("graphql").full_gem_path}/")
    end

    # The first method that a class of graphql-ruby answers, but the ones
    # listed, that a file outside graphql-ruby defines on the class asked
    # about or on anything it inherits, a reopened class of the gem too.
    # @rbs mod: untyped
    # @rbs base: untyped
    # @rbs listed: Array[Symbol]
    #: (untyped, untyped, Array[Symbol]) -> Symbol?
    def self.overridden(mod, base, listed)
      asked = base.instance_methods + base.private_instance_methods - Object.instance_methods - Object.private_instance_methods + [:initialize] - listed
      among = mod.ancestors - Object.ancestors - Object.singleton_class.ancestors
      (asked + RUBY).find do |name|
        holding = among.select { |one| one.method_defined?(name, false) || one.private_method_defined?(name, false) }
        (holding.any? { gem_module?(_1) } || RUBY.include?(name)) && holding.any? { !library?(_1.instance_method(name)) }
      end
    end

    # The class of an object, or its singleton class where the object holds
    # methods or modules of its own.
    # @rbs object: untyped
    #: (untyped) -> untyped
    def self.behind(object)
      own = object.singleton_class
      plain = own.ancestors.drop(1) == object.class.ancestors && own.instance_methods(false).empty? && own.private_instance_methods(false).empty?
      plain ? object.class : own
    end

    # Whether a class or module is one of graphql-ruby's own, or the
    # singleton class of one.
    # @rbs mod: Module
    #: (Module) -> bool
    def self.gem_module?(mod)
      mod = mod.attached_object if mod.is_a?(Class) && mod.singleton_class?
      return false unless mod.is_a?(Module) && (given = name(mod))

      file, = Object.const_source_location(given)
      !file.nil? && file.start_with?("#{Gem.loaded_specs.fetch("graphql").full_gem_path}/")
    end

    # @rbs base: untyped
    #: (untyped) -> Array[untyped]
    def self.below(base) = ObjectSpace.each_object(base.singleton_class).select { |one| one.is_a?(Class) && !one.singleton_class? && !one.equal?(base) }

    # The classes under one that are not graphql-ruby's own.
    # @rbs base: untyped
    #: (untyped) -> Array[untyped]
    def self.descendants(base) = below(base).reject { gem_module?(_1) }.sort_by { name(_1).to_s }

    # A class may answer name itself, and Ruby gives a class under one with
    # no name a name that no code can write.
    # @rbs mod: Module
    #: (Module) -> String?
    def self.name(mod) = MODULE_NAME.bind_call(mod)&.then { _1 unless _1.start_with?("#") }

    # One reading of the arguments. It keeps what an input object's own
    # arguments give, since a default of the object may add a nil to them.
    class Reading
      # @rbs @inputs: Array[untyped]
      # @rbs @defaulted: Set[untyped]
      # @rbs @fields: Array[untyped]
      # @rbs @overridden: Hash[Array[untyped], Symbol?]
      # @rbs @own: Hash[untyped, bool]
      # @rbs @filtered: bool

      # Whether the app says itself, for a request, which declarations there
      # are. Its body then runs between the query and the method.
      attr_reader :hiding #: bool

      #: () -> void
      def initialize
        @overridden = {}
        @own = {}
        # A schema's own visible? speaks for every declaration.
        @filtered = GraphqlArguments.below(::GraphQL::Schema).any? { own?(_1.singleton_class) } || own?(::GraphQL::Schema.singleton_class)
        @inputs = GraphqlArguments.descendants(::GraphQL::Schema::InputObject)
        @fields = ObjectSpace.each_object(::GraphQL::Schema::Field).to_a
        @fields.each { |field| field.ensure_loaded if field.respond_to?(:ensure_loaded) }
        definitions = ObjectSpace.each_object(::GraphQL::Schema::Argument).to_a #: Array[untyped]
        # The arguments inside the default of an input object take the
        # default's own values, with no validation.
        defaulted = definitions.select { _1.default_value? && input?(_1.type.unwrap) }.map { _1.type.unwrap }
        types = [::GraphQL::Schema::InputObject, ::GraphQL::Schema::Enum, ::GraphQL::Schema::Scalar].flat_map { [_1, *GraphqlArguments.below(_1)] }
        @hiding = @filtered || types.any? { own?(_1.singleton_class) } || [*definitions, *ObjectSpace.each_object(::GraphQL::Schema::EnumValue)].any? { own?(GraphqlArguments.behind(_1)) }
        loop do
          inside = defaulted.flat_map { |input| declared(input).map { _1.type.unwrap }.select { |type| input?(type) } }
          break if (inside - defaulted).empty?

          defaulted |= inside
        end
        @defaulted = defaulted.to_set
      end

      # The keywords that each `resolve` takes, by the class or module that
      # defines it. A def that a class inherits, or reaches by super, runs
      # with the arguments of that class too, so it takes them all.
      #: () -> Array[Hash[Symbol, untyped]]
      def resolvers
        rows = Hash.new { |all, key| all[key] = [] } #: Hash[[String, String], Array[Hash[Symbol, untyped]]]
        GraphqlArguments.descendants(::GraphQL::Schema::Resolver).each do |resolver|
          given = arguments_of(resolver)
          resolver.ancestors.take_while { !_1.equal?(::GraphQL::Schema::Resolver) }.each do |owner|
            next unless owner.method_defined?(:resolve, false) && !GraphqlArguments.gem_module?(owner) && (named = GraphqlArguments.name(owner))

            above = ahead(resolver, owner)
            owner.instance_method(:resolve).parameters.each do |kind, keyword|
              next unless %i[key keyreq].include?(kind)

              fact = given[keyword] || none("#{GraphqlArguments.name(resolver) || "a resolver with no name"} declares no argument for it")
              fact = none("a class or module with no name defines resolve ahead of it") if above.include?(nil)
              # A query that leaves out a keyword with no default never gets
              # into the def.
              rows[[named, keyword.to_s]] << fact.merge(absent: fact[:absent] && kind == :key, default: kind == :key, ahead: above.compact)
            end
          end
        end
        rows.sort.map { |(owner, keyword), found| { owner: owner, name: keyword, **joined(found) } }
      end

      # The readers of each input object. An object of a class below passes
      # for one of this class.
      #: () -> Array[Hash[Symbol, untyped]]
      def inputs
        @inputs.flat_map do |input|
          next [] unless (named = GraphqlArguments.name(input))

          declared(input).map(&:keyword).uniq.sort.map do |keyword|
            found = [input, *@inputs.select { _1 < input }].map { reader(_1, keyword) }
            { owner: named, name: keyword.to_s, **joined(found) }
          end
        end
      end

      private

      # The classes and modules whose `resolve` answers before the owner's,
      # and hands it what it likes. Their texts say what, where the app
      # holds them.
      # @rbs resolver: untyped
      # @rbs owner: untyped
      #: (untyped, untyped) -> Array[String?]
      def ahead(resolver, owner)
        above = resolver.ancestors.take_while { !_1.equal?(owner) }
        above.select { (_1.method_defined?(:resolve, false) || _1.private_method_defined?(:resolve, false)) && !GraphqlArguments.gem_module?(_1) }.map { GraphqlArguments.name(_1) }
      end

      # @rbs reason: String
      #: (String) -> Hash[Symbol, untyped]
      def none(reason) = { reads: nil, empty: false, absent: false, enum: false, default: false, ahead: [], reason: reason }

      # Whether the app answers visible? for what a class makes, or for the
      # class whose singleton class this is.
      # @rbs mod: untyped
      #: (untyped) -> bool
      def own?(mod) = @own.fetch(mod) { @own[mod] = GraphqlArguments.own?(mod, :visible?) }

      # Every definition of an argument that a query may meet on a class: the
      # nearest of each name, and the ones above it where that one may be
      # hidden from the query, since the next then answers.
      # @rbs holder: untyped
      #: (untyped) -> Array[untyped]
      def declared(holder)
        settled = Set.new #: Set[String]
        holder.ancestors.select { _1.respond_to?(:own_arguments) }.flat_map do |one|
          one.own_arguments.reject { |name, _| settled.include?(name) }.flat_map do |name, definitions|
            definitions = [*definitions]
            settled << name unless definitions.all? { hidden?(_1) }
            definitions
          end
        end
      end

      # Whether a query may not see the argument: by the argument's own
      # visible?, or by the one of its type.
      # @rbs argument: untyped
      #: (untyped) -> bool
      def hidden?(argument)
        return true if @filtered || argument.loads || own?(GraphqlArguments.behind(argument))

        type = argument.type.unwrap
        return true if own?(type.singleton_class)
        return false unless type < ::GraphQL::Schema::Enum

        hidden = type.all_enum_value_definitions.all? { own?(GraphqlArguments.behind(_1)) }
        hidden ? true : false
      rescue StandardError
        true
      end

      # An app has thousands of fields and few classes of them.
      # @rbs mod: untyped
      # @rbs base: untyped
      # @rbs listed: Array[Symbol]
      #: (untyped, untyped, Array[Symbol]) -> Symbol?
      def overridden(mod, base, listed)
        @overridden.fetch([mod, base, listed]) { |key| @overridden[key] = GraphqlArguments.overridden(mod, base, listed) }
      end

      # Every definition that a query may pick counts, so their types join.
      # @rbs found: Array[Hash[Symbol, untyped]]
      #: (Array[Hash[Symbol, untyped]]) -> Hash[Symbol, untyped]
      def joined(found)
        reason = found.filter_map { _1[:reason] }.first
        reads = found.flat_map { _1[:reads].to_a }.uniq.sort
        { reads: reason ? nil : reads, empty: found.any? { _1[:empty] }, absent: found.any? { _1[:absent] }, enum: found.any? { _1[:enum] },
          default: found.any? { _1[:default] }, ahead: found.flat_map { _1[:ahead] }.uniq.sort, reason: reason }
      end

      # What the arguments of a resolver hand to its `resolve`, by keyword.
      # @rbs resolver: untyped
      #: (untyped) -> Hash[Symbol, Hash[Symbol, untyped]]
      def arguments_of(resolver)
        fields = @fields.select { _1.resolver.equal?(resolver) }
        said = GraphqlArguments.name(resolver) || "a resolver with no name"
        broken = unread(resolver, fields, said)
        extras = [*resolver.extras, *fields.flat_map { |field| [*field.extras, *field.extensions.flat_map { _1.added_extras.to_a }] }]
        spread = resolver < ::GraphQL::Schema::HasSingleInputArgument
        definitions = [*declared(resolver), *(spread ? declared(resolver.input_type) : fields.flat_map { _1.own_arguments.values.flatten })].uniq(&:object_id)
        given = definitions.group_by(&:keyword).to_h do |keyword, ones|
          reason = broken
          reason ||= "#{keyword} is an extra of the field too" if extras.include?(keyword)
          reason ||= "#{said} defines load_#{keyword}" if resolver.method_defined?("load_#{keyword}") || resolver.private_method_defined?("load_#{keyword}")
          [keyword, reason ? none(reason) : joined(ones.map { fact(_1) })]
        end
        extras.each { |extra| given[extra] ||= none("it is an extra of the field and no argument") }
        given
      end

      # Why a body on the way to the method may change an argument.
      # @rbs resolver: untyped
      # @rbs fields: Array[untyped]
      # @rbs said: String
      #: (untyped, Array[untyped], String) -> String?
      def unread(resolver, fields, said)
        return "#{said} runs #{resolver.resolve_method} and not resolve" unless resolver.resolve_method == :resolve

        listed = DECLARING + LOGIC
        # The gem's own class that is nearest: a Relay mutation has more
        # methods on the way than a resolver.
        base = resolver.ancestors.find { _1.is_a?(Class) && GraphqlArguments.gem_module?(_1) }
        own = overridden(resolver, base, listed) || overridden(resolver.singleton_class, base.singleton_class, listed)
        return "#{said} defines #{own}, which graphql-ruby calls on the way to resolve" if own

        fields.each do |field|
          changed = overridden(GraphqlArguments.behind(field), ::GraphQL::Schema::Field, DECLARING)
          return "the class of the field #{field.path} defines #{changed}, which graphql-ruby calls on the way to resolve" if changed

          extension = field.extensions.find { !EXTENSIONS.include?(_1.class.name) }
          return "the field #{field.path} has the extension #{extension.class}, which may change its arguments" if extension
        end
        return unless resolver < ::GraphQL::Schema::HasSingleInputArgument

        own = unread_input(resolver.input_type)
        own && "the input class of #{said} defines #{own}, which graphql-ruby calls on the way to resolve"
      end

      # @rbs input: untyped
      #: (untyped) -> Symbol?
      def unread_input(input)
        base = ::GraphQL::Schema::InputObject
        overridden(input, base, DECLARING - [:initialize] + READING) || overridden(input.singleton_class, base.singleton_class, DECLARING)
      end

      # @rbs input: untyped
      # @rbs keyword: Symbol
      #: (untyped, Symbol) -> Hash[Symbol, untyped]
      def reader(input, keyword)
        said = GraphqlArguments.name(input) || "an input object with no name"
        reason = unread_input(input)&.then { |own| "#{said} defines #{own}, which a reader of an argument calls or graphql-ruby does before it" }
        reason ||= "#{said} is the type of an argument with a default, whose values take no validation" if @defaulted.include?(input)
        reason ||= "#{said} has a method #{keyword} of its own" unless input.method_defined?(keyword) && GraphqlArguments.library?(input.instance_method(keyword))
        return none(reason) if reason

        found = joined(declared(input).select { _1.keyword == keyword }.map { fact(_1) })
        # A reader gives nil for an argument that the query leaves out.
        found.merge(empty: found[:empty] || found[:absent], absent: false)
      end

      # What one definition of an argument gives.
      # @rbs argument: untyped
      #: (untyped) -> Hash[Symbol, untyped]
      def fact(argument)
        own = overridden(GraphqlArguments.behind(argument), ::GraphQL::Schema::Argument, DECLARING)
        return none("the class of the argument defines #{own}, which graphql-ruby calls on the way to the method") if own
        return none("the argument has a prepare, whose value the method gets") if argument.prepare
        return none("the argument loads an object of the app") if argument.loads

        return none("the argument has a validator of the app's own, which may raise an error that a schema rescues") unless plain?(argument)

        required = argument.type.non_null?
        type = required ? argument.type.of_type : argument.type
        return none("a list may hold a nil that no declaration says") if type.list?

        reads, reason = gives(type)
        return none(reason.to_s) unless reads

        emptied = false
        if argument.default_value? && !argument.default_value.nil?
          return none("the argument has a default that is an input object") if input?(type)

          given = type.coerce_isolated_input(argument.default_value)
          chosen = type < ::GraphQL::Schema::Enum
          # The cast of an enum's default gives nil where the value is hidden.
          emptied = given.nil? || (chosen && (@filtered || type.all_enum_value_definitions.any? { own?(GraphqlArguments.behind(_1)) }))
          kind = VALUES.fetch(given.class.name, nil)
          return none("the argument has a default that is no plain value") if kind.nil? && !given.nil?

          reads |= [kind] if kind && !chosen
        elsif argument.default_value?
          emptied = true
        end
        replaced = argument.replace_null_with_default? && !emptied
        { reads: reads, empty: emptied || (!required && !replaced), absent: hidden?(argument) || (!required && !argument.default_value?), enum: type < ::GraphQL::Schema::Enum || false,
          default: false, ahead: [], reason: nil }
      rescue StandardError => e
        none("graphql-ruby raised #{e.class} when it was asked about the argument")
      end

      # Whether each validator of an argument or an input object is one of
      # graphql-ruby's own.
      # @rbs holder: untyped
      #: (untyped) -> bool
      def plain?(holder) = holder.validators.all? { |one| GraphqlArguments.gem_module?(one.class) && one.singleton_methods.empty? }

      # The classes, or the values of an enum, that the cast of a type gives, or why they are not
      # known.
      # @rbs type: untyped
      #: (untyped) -> [Array[String]?, String?]
      def gives(type)
        named = GraphqlArguments.name(type)
        return [nil, "an ID is a text, and apps hand it to keys that are numbers"] if named == ID

        if named && (known = GIVES[named])
          return [[known], nil] if type.equal?(Object.const_get(named)) && !overridden(type.singleton_class, ::GraphQL::Schema::Scalar.singleton_class, DECLARING)

          return [nil, "#{named} has a cast or a check of its own"]
        end
        return enum(type, named) if type < ::GraphQL::Schema::Enum
        return [nil, "#{named || "a type with no name"} is a type sigfactory does not know"] unless input?(type)
        return [nil, "the input object has no name"] unless named

        return [nil, "#{named} has a validator of the app's own, which may raise an error that a schema rescues"] unless plain?(type)

        unread_by = unread_input(type)
        unread_by ? [nil, "#{named} defines #{unread_by}, which gives the value or changes it"] : [["::#{named}"], nil]
      end

      # @rbs type: untyped
      # @rbs named: String?
      #: (untyped, String?) -> [Array[String]?, String?]
      def enum(type, named)
        own = overridden(type.singleton_class, ::GraphQL::Schema::Enum.singleton_class, DECLARING)
        return [nil, "#{named || "an enum with no name"} defines #{own}, which says what its values are"] if own

        values = type.all_enum_value_definitions
        own = values.filter_map { overridden(GraphqlArguments.behind(_1), ::GraphQL::Schema::EnumValue, DECLARING - %i[value authorized? accessible?]) }.first
        return [nil, "the class of a value of #{named} defines #{own}"] if own

        kinds = values.map { VALUES[_1.value.class.name] }
        return [nil, "#{named} has a value that is no plain one"] if kinds.include?(nil) || kinds.empty?

        written = values.map { literal(_1.value) }.uniq
        return [nil, "#{named} has more than #{WRITTEN_OUT} values"] if written.size > WRITTEN_OUT

        [written, nil]
      end

      # The type of one value of an enum. A class would refuse right code,
      # such as `order(created_at: direction)`, so it is the value itself
      # where RBS surely reads it as Ruby does.
      # @rbs value: untyped
      #: (untyped) -> String
      def literal(value)
        case value
        when Integer then value.to_s
        when Symbol then value.match?(/\A[a-z_][a-zA-Z0-9_]*\z/) ? value.inspect : "::Symbol"
        when String then value.match?(%r{\A[a-zA-Z0-9_ .,/+-]*\z}) ? "\"#{value}\"" : "::String"
        else VALUES.fetch(value.class.name)
        end
      end

      # @rbs type: untyped
      #: (untyped) -> bool
      def input?(type) = type.is_a?(Class) && type < ::GraphQL::Schema::InputObject ? true : false
    end
  end
end
