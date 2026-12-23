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
    # name. BigInt and JSON give more than one class.
    GIVES = {
      "GraphQL::Types::Boolean" => "bool",
      "GraphQL::Types::Float" => "::Float",
      "GraphQL::Types::ID" => "::String",
      "GraphQL::Types::ISO8601Date" => "::Date",
      "GraphQL::Types::ISO8601DateTime" => "::Time",
      "GraphQL::Types::Int" => "::Integer",
      "GraphQL::Types::String" => "::String"
    }.freeze #: Hash[String, String]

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
      { broken: schemas.filter_map { unread(_1) }.first, unchecked: schemas.filter_map { unchecked(_1) }.first,
        schemas: named([::GraphQL::Schema, *schemas]), family: named(family), declaring: named(declaring),
        arguments: reading.resolvers, readers: reading.inputs }
    end

    # @rbs mods: Array[Module]
    #: (Array[Module]) -> Array[String]
    def self.named(mods) = mods.filter_map { name(_1) }.uniq.sort

    # Why no argument of a schema's fields has a type, nil where they can.
    # @rbs schema: untyped
    #: (untyped) -> String?
    def self.unread(schema)
      said = name(schema) || "a schema with no name"
      return "#{said} runs its queries with GraphQL::Execution::Next" if schema.respond_to?(:execute_next) || schema.respond_to?(:multiplex_next)
      return "#{said} defines type_error, whose value may become the argument" unless library?(schema.method(:type_error))

      # What the bodies on the way raise: the gem's own, and Ruby's for a
      # text that a date or a pattern cannot take.
      raised = [::GraphQL::Error, *descendants(::GraphQL::Error), RangeError, Regexp::TimeoutError, Encoding::CompatibilityError]
      caught = raised.find { ::GraphQL::Execution::Errors.find_handler_for(schema, _1) }
      return "#{said} rescues #{caught}, and what the handler gives may become the argument" if caught

      own = overridden(schema.singleton_class, ::GraphQL::Schema.singleton_class, SCHEMA)
      own && "#{said} defines #{own}, which graphql-ruby calls on the way to the method"
    end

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

      #: () -> void
      def initialize
        @overridden = {}
        @inputs = GraphqlArguments.descendants(::GraphQL::Schema::InputObject)
        @fields = ObjectSpace.each_object(::GraphQL::Schema::Field).to_a
        @fields.each { |field| field.ensure_loaded if field.respond_to?(:ensure_loaded) }
        definitions = ObjectSpace.each_object(::GraphQL::Schema::Argument).to_a #: Array[untyped]
        # The arguments inside the default of an input object take the
        # default's own values, with no validation.
        defaulted = definitions.select { _1.default_value? && input?(_1.type.unwrap) }.map { _1.type.unwrap }
        loop do
          inside = defaulted.flat_map { |input| input.all_argument_definitions.map { _1.type.unwrap }.select { |type| input?(type) } }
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

            owner.instance_method(:resolve).parameters.each do |kind, keyword|
              next unless %i[key keyreq].include?(kind)

              rows[[named, keyword.to_s]] << (given[keyword] || { reads: nil, empty: false, absent: true, enum: false, reason: "#{GraphqlArguments.name(resolver) || "a resolver with no name"} declares no argument for it" })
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

          input.all_argument_definitions.map(&:keyword).uniq.sort.map do |keyword|
            found = [input, *@inputs.select { _1 < input }].map { reader(_1, keyword) }
            { owner: named, name: keyword.to_s, **joined(found) }
          end
        end
      end

      private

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
        { reads: reason ? nil : reads, empty: found.any? { _1[:empty] }, absent: found.any? { _1[:absent] }, enum: found.any? { _1[:enum] }, reason: reason }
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
        definitions = [*resolver.all_argument_definitions, *(fields.flat_map(&:all_argument_definitions) unless spread)].uniq(&:object_id)
        given = definitions.group_by(&:keyword).to_h do |keyword, ones|
          reason = broken
          reason ||= "#{keyword} is an extra of the field too" if extras.include?(keyword)
          reason ||= "#{said} defines load_#{keyword}" if resolver.method_defined?("load_#{keyword}") || resolver.private_method_defined?("load_#{keyword}")
          [keyword, reason ? { reads: nil, empty: false, absent: false, enum: false, reason: reason } : joined(ones.map { fact(_1) })]
        end
        extras.each { |extra| given[extra] ||= { reads: nil, empty: false, absent: false, enum: false, reason: "it is an extra of the field and no argument" } }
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
        return { reads: nil, empty: false, absent: false, enum: false, reason: reason } if reason

        found = joined(input.all_argument_definitions.select { _1.keyword == keyword }.map { fact(_1) })
        # A reader gives nil for an argument that the query leaves out.
        found.merge(empty: found[:empty] || found[:absent], absent: false)
      end

      # What one definition of an argument gives.
      # @rbs argument: untyped
      #: (untyped) -> Hash[Symbol, untyped]
      def fact(argument)
        none = ->(reason) { { reads: nil, empty: false, absent: false, enum: false, reason: reason } }
        own = overridden(GraphqlArguments.behind(argument), ::GraphQL::Schema::Argument, DECLARING)
        return none.("the class of the argument defines #{own}, which graphql-ruby calls on the way to the method") if own
        return none.("the argument has a prepare, whose value the method gets") if argument.prepare
        return none.("the argument loads an object of the app") if argument.loads

        return none.("the argument has a validator of the app's own, which may raise an error that a schema rescues") unless plain?(argument)

        required = argument.type.non_null?
        type = required ? argument.type.of_type : argument.type
        return none.("a list may hold a nil that no declaration says") if type.list?

        reads, reason = gives(type)
        return none.(reason) unless reads

        emptied = false
        if argument.default_value? && !argument.default_value.nil?
          return none.("the argument has a default that is an input object") if input?(type)

          kind = GraphqlArguments::VALUES.fetch(type.coerce_isolated_input(argument.default_value).class.name, nil)
          reads |= [kind] if kind
          emptied = kind.nil?
        elsif argument.default_value?
          emptied = true
        end
        replaced = argument.replace_null_with_default? && !emptied
        { reads: reads, empty: emptied || (!required && !replaced), absent: !required && !argument.default_value?, enum: type < ::GraphQL::Schema::Enum || false, reason: nil }
      rescue StandardError => e
        { reads: nil, empty: false, absent: false, enum: false, reason: "graphql-ruby raised #{e.class} when it was asked about the argument" }
      end

      # Whether each validator of an argument or an input object is one of
      # graphql-ruby's own.
      # @rbs holder: untyped
      #: (untyped) -> bool
      def plain?(holder) = holder.validators.all? { |one| GraphqlArguments.gem_module?(one.class) && one.singleton_methods.empty? }

      # The classes that the cast of a type gives, or why they are not
      # known.
      # @rbs type: untyped
      #: (untyped) -> [Array[String]?, String?]
      def gives(type)
        named = GraphqlArguments.name(type)
        if named && (known = GIVES[named])
          return [[known], nil] if type.equal?(Object.const_get(named)) && type.singleton_class.method_defined?(:coerce_input) && GraphqlArguments.library?(type.method(:coerce_input))

          return [nil, "#{named} has a cast of its own"]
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

        [kinds.uniq, nil]
      end

      # @rbs type: untyped
      #: (untyped) -> bool
      def input?(type) = type.is_a?(Class) && type < ::GraphQL::Schema::InputObject
    end
  end
end
