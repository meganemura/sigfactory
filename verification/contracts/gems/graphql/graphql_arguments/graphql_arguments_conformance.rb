# frozen_string_literal: true

# Declares an argument of each type on a made-up mutation, on a Relay
# mutation, and in an input object, where it must be given and where not,
# and sends each a list of literals and variables. It hands the contract
# the classes that `resolve` and the readers got. It runs on the locked
# archive of graphql-ruby and boots no application.

require_relative "../../../conformance"

Contracts::Conformance.run("graphql_arguments", on: :archives, dependencies_of: %w[graphql]) do |check|
  require "date"
  require "logger"
  require "time"
  require "graphql"

  weight = Class.new(GraphQL::Schema::Enum) do
    graphql_name "Weight"
    value "LIGHT", value: 1
    value "HEAVY"
  end
  types = { "Int" => GraphQL::Types::Int, "Float" => GraphQL::Types::Float, "String" => GraphQL::Types::String, "ID" => GraphQL::Types::ID,
            "Boolean" => GraphQL::Types::Boolean, "ISO8601Date" => GraphQL::Types::ISO8601Date, "ISO8601DateTime" => GraphQL::Types::ISO8601DateTime, "Enum" => weight }
  # The query names a type as the schema does.
  names = types.transform_values(&:graphql_name)
  literals = ["null", "3", "2147483648", "1.5", "1e400", "\"\"", "\"3\"", "\"2026-01-02\"", "\"2026-01-02T03:04:05Z\"", "\"LIGHT\"", "true", "LIGHT", "HEAVY", "[3]", "{ a: 3 }"]
  values = [nil, 3, 2**31, 1.5, "", "3", "2026-01-02", "2026-01-02T03:04:05Z", "LIGHT", "HEAVY", true, false, [3], { "a" => 3 }]

  got = [] #: Array[String]
  mutation = lambda do |base, name, type, required|
    Class.new(base) do
      graphql_name name
      argument :slot, type, required: required
      field :done, GraphQL::Types::Boolean
      define_method(:resolve) { |slot: nil, **| got << slot.class.name and { done: true } }
    end
  end
  made = lambda do |type, required, strict|
    parcel = Class.new(GraphQL::Schema::InputObject) do
      graphql_name "ParcelInput"
      argument :slot, type, required: required
    end
    plain = mutation.(GraphQL::Schema::Mutation, "SendParcel", type, required)
    relay = mutation.(GraphQL::Schema::RelayClassicMutation, "SendParcelAgain", type, required)
    holder = Class.new(GraphQL::Schema::Mutation) do
      graphql_name "HoldParcel"
      argument :parcel, parcel
      field :done, GraphQL::Types::Boolean
      define_method(:resolve) { |parcel:| (got << parcel.slot.class.name << parcel[:slot].class.name) and { done: true } }
    end
    root = Class.new(GraphQL::Schema::Object) do
      graphql_name "Mutation"
      field :plain, mutation: plain
      field :relay, mutation: relay
      field :held, mutation: holder
    end
    # A variable can have only a type that the schema holds.
    asked = Class.new(GraphQL::Schema::Object) do
      graphql_name "Query"
      field(:name, GraphQL::Types::String) { types.each { |key, held| argument key.downcase, held, required: false } }
    end
    Class.new(GraphQL::Schema) do
      query asked
      mutation root
      allow_legacy_invalid_variable_usages(false) if strict
      # It warns of each variable of another type.
      default_logger(Logger.new(IO::NULL))
    end
  end

  ways = { "plain(slot: %s)" => "plain", "relay(input: { slot: %s })" => "relay", "held(parcel: { slot: %s })" => "held" }
  sent = lambda do |schema, name, required|
    ways.each_key do |way|
      literals.each { |literal| schema.execute("mutation { #{format(way, literal)} { done } }") }
      declared = names.values.product(["", "!", " = null"]).map(&:join)
      declared.product(values) { |type, value| schema.execute("mutation($v: #{type}) { #{format(way, "$v")} { done } }", variables: { "v" => value }) }
      # A fragment that both a right and a wrong operation use. The check
      # that graphql-ruby had before looked at the operation before it only.
      declared.product(values) do |type, value|
        shared = "fragment F on Mutation { #{format(way, "$v")} { done } }"
        schema.execute("mutation B($v: #{type}) { ...F } mutation A($v: #{name}!) { ...F } #{shared}", variables: { "v" => value }, operation_name: "B")
      end
      schema.execute("mutation($v: #{name}#{"!" if required}) { #{format(way, "$v")} { done } }")
    end
    # The argument left out, which only an optional one allows.
    schema.execute("mutation { plain { done } relay(input: {}) { done } held(parcel: {}) { done } }")
    schema.execute("mutation { relay(input: {}) { done } }")
    schema.execute("mutation { held(parcel: {}) { done } }")
  end

  seen = check.observing do
    { required: true, optional: false }.transform_values do |required|
      types.to_h do |key, type|
        got.clear
        sent.(made.(type, required, required), names.fetch(key), required)
        [key, got.uniq.sort]
      end
    end
  end

  check.holds("a default goes through the cast, and replace_null_with_default leaves no nil") do
    got.clear
    parcel = Class.new(GraphQL::Schema::Mutation) do
      graphql_name "SendParcel"
      argument :slot, GraphQL::Types::Int, required: false, default_value: 7, replace_null_with_default: true
      field :done, GraphQL::Types::Boolean
      define_method(:resolve) { |slot:| got << slot.class.name and { done: true } }
    end
    root = Class.new(GraphQL::Schema::Object) { graphql_name("Mutation") && field(:plain, mutation: parcel) }
    schema = Class.new(GraphQL::Schema) { mutation(root) }
    schema.execute("mutation { plain { done } }")
    schema.execute("mutation { plain(slot: null) { done } }")
    got == %w[Integer Integer]
  end

  # Why a required argument has no type under the setting's default: the
  # same requests bring a nil there.
  check.holds("a schema that does not set allow_legacy_invalid_variable_usages to false gives a required argument nil") do
    got.clear
    sent.(made.(GraphQL::Types::Int, true, false), "Int", true)
    got.include?("NilClass")
  end
  check.saw(**seen)
end
