# frozen_string_literal: true

# Ways that a method of a GraphQL type gets a value outside the class that
# its argument declares, beside the ones the rule on paper names. Each row is
# a small schema and one query. The argument is an Integer that must be given,
# unless the row says so.
#
#   GEM_PATH=<gems with graphql 2.6.17> ruby verification/graphql_arguments/ways.rb [NAMES]
require "graphql"
require "logger"
require "date"

$got = nil

# The schema of a query type, with the settings of a row.
def made(query, more = nil)
  Class.new(GraphQL::Schema) do
    query(query)
    class_exec(&more) if more
  end
end

# A schema with one field, whose method keeps what it got.
def schema(argument: [:v, Integer], options: {}, field: {}, type: nil, more: nil, &body)
  query = Class.new(GraphQL::Schema::Object) do
    graphql_name "Query"
    class_exec(&type) if type
    field(:a, String, **field) { argument(*argument, **options) }
    define_method(:a) { |v: :absent, **rest| ($got = rest.empty? ? v : rest) && "" }
    class_exec(&body) if body
  end
  made(query, more)
end

def input(name = "In", *arguments, **options, &body)
  Class.new(GraphQL::Schema::InputObject) do
    graphql_name name
    argument(*(arguments.empty? ? [:v, Integer] : arguments), **options)
    class_exec(&body) if body
  end
end

# A field that takes an input object and keeps what its reader gives.
def taking(type, options: {}, field: {}, more: nil)
  query = Class.new(GraphQL::Schema::Object) do
    graphql_name "Query"
    field(:a, String, **field) { argument :i, type, **options }
    define_method(:a) { |i: nil| ($got = i&.v) && "" }
  end
  made(query, more)
end

ROWS = {} # rubocop:disable Style/MutableConstant
def row(name, &block) = ROWS[name] = block

row("control") { schema.execute("{ a(v: 3) }") }

# 1. The declaration is not the one the row of fields gives.
row("two declarations of the argument, one per version") do
  versioned = Class.new(GraphQL::Schema::Argument) do
    define_method(:initialize) { |*args, version: nil, **rest, &block| (@version = version) && super(*args, **rest, &block) }
    define_method(:visible?) { |context| super(context) && (@version.nil? || @version == (context[:version] || 1)) }
  end
  fields = Class.new(GraphQL::Schema::Field) { argument_class versioned }
  query = Class.new(GraphQL::Schema::Object) do
    graphql_name "Query"
    field_class fields
    field(:a, String) { argument(:v, Integer, version: 1) && argument(:v, String, version: 2) }
    def a(v:) = ($got = v) && ""
  end
  made(query, -> { use GraphQL::Schema::Visibility }).execute("{ a(v: \"t\") }", context: { version: 2 })
end
row("an enum whose values the app makes for each query") do
  shades = Class.new(GraphQL::Schema::Enum) do
    graphql_name "Shade"
    value "RED", value: 1
    def self.enum_values(context = GraphQL::Query::NullContext.instance) = super + [enum_value_class.new("BLUE", value: "blue", owner: self)]
  end
  schema(argument: [:v, shades]).execute("{ a(v: BLUE) }")
end
row("an enum with a value of nil, which must be given") do
  shades = Class.new(GraphQL::Schema::Enum) { graphql_name("Shade") && value("NONE", value: nil) && value("RED", value: 1) }
  schema(argument: [:v, shades]).execute("{ a(v: NONE) }")
end

# 2. A name that is an argument and something else.
row("extras: with the name of an argument") { schema(argument: [:path, Integer], field: { extras: [:path] }).execute("{ a(path: 3) }") }

# 3. A default, for an argument that has one.
row("a default of \"3\"") { schema(options: { required: false, default_value: "3" }).execute("{ a }") }
row("a default of 3.5, required") { schema(options: { default_value: 3.5 }).execute("{ a }") }
row("replace_null_with_default and a default of \"3\"") { schema(options: { required: false, default_value: "3", replace_null_with_default: true }).execute("{ a(v: null) }") }
row("a time inside the default of an input object") do
  taking(input("In", :v, GraphQL::Types::ISO8601DateTime), options: { required: false, default_value: { v: Time.at(0) } }).execute("{ a }")
end
row("a text inside the default of an input object") { taking(input, options: { required: false, default_value: { v: "3" } }).execute("{ a }") }

# 4. No validation, and no `validate:` in the text.
row("query.validate = false") do
  query = GraphQL::Query.new(schema, "{ a(v: \"3\") }")
  query.validate = false
  query.result
end
row("another static_validator") do
  silent = GraphQL::StaticValidation::Validator.new(schema: one = schema, rules: [])
  GraphQL::Query.new(one, "{ a(v: \"3\") }", static_validator: silent).result
end
row("options of execute from a hash") { schema.execute("{ a(v: \"3\") }", **{ "validate" => false }.transform_keys(&:to_sym)) }
row("the library's own test helper") do
  require "graphql/testing/helpers"
  one = schema
  Object.new.extend(GraphQL::Testing::Helpers).run_graphql_field(one, "Query.a", Object.new, arguments: { v: "3" })
end

# 5. A call that enters in the middle.
row("field.resolve") do
  one = schema
  query = GraphQL::Query.new(one, "{ __typename }")
  one.query.fields["a"].resolve(one.query.send(:new, nil, query.context), { v: "own" }, query.context)
end
row("resolve_with_support of a mutation") do
  change = Class.new(GraphQL::Schema::Mutation) { graphql_name("Change") && argument(:v, Integer) && field(:ok, String) && define_method(:resolve) { |v:| $got = v } }
  change.new(object: nil, context: GraphQL::Query.new(schema, "{ __typename }").context, field: change.payload_type.fields["ok"]).resolve_with_support(v: "own")
end
row("call_resolve of a mutation") do
  change = Class.new(GraphQL::Schema::Mutation) { graphql_name("Change") && argument(:v, Integer) && field(:ok, String) && define_method(:resolve) { |v:| $got = v } }
  change.new(object: nil, context: GraphQL::Query.new(schema, "{ __typename }").context, field: nil).call_resolve(v: "own")
end

# 6. Code of the app that holds the hash of the arguments.
row("a complexity that writes its arguments") { schema(field: { complexity: ->(_, given, _) { (given[:v] = "written") && 1 } }, more: -> { max_complexity 100 }).execute("{ a(v: 3) }") }
row("an analyzer that writes the arguments") do
  analyzer = Class.new(GraphQL::Analysis::Analyzer) do
    def on_enter_field(node, _, visitor) = visitor.query.arguments_for(node, visitor.field_definition).keyword_arguments[:v] = "written"
    def result = nil
  end
  schema(more: -> { query_analyzer(analyzer) }).execute("{ a(v: 3) }")
end
row("a validator of the app's that writes") do
  writer = Class.new(GraphQL::Schema::Validator) { def validate(_object, _context, value) = (value[:v] = "written") && nil }
  GraphQL::Schema::Validator.install(:writer, writer)
  schema(field: { validates: { writer: {} } }).execute("{ a(v: 3) }")
end

# 7. A reader of an input object.
row("a def of the reader's name in the input object") { taking(input { def v = super.to_s }).execute("{ a(i: { v: 3 }) }") }
row("an own def of the reader") { taking(input { def v = self[:v].to_s }).execute("{ a(i: { v: 3 }) }") }
row("an own [] of the input object") { taking(input { def [](key) = super.to_s }).execute("{ a(i: { v: 3 }) }") }
row("overwrite_argument in initialize") { taking(input { def initialize(...) = super && overwrite_argument(:v, "own") }).execute("{ a(i: { v: 3 }) }") }
row("deconstruct_keys(nil) written") { taking(input { def prepare = (deconstruct_keys(nil)[:v] = "written") && self }).execute("{ a(i: { v: 3 }) }") }

# 8. Two schemas over one type.
row("a second schema with rescue_from") do
  first = schema(options: { validates: { numericality: { less_than: 2 } } })
  made(first.query, -> { rescue_from(StandardError) { |*| "handled" } }).execute("{ a(v: 3) }")
end

# 9. The library's other way to run a query.
NEXT = -> { use GraphQL::Execution::Next, as_default: true }
row("the other engine: control") { schema(field: { resolve_legacy_instance_method: true }, more: NEXT).execute("{ a(v: 3) }") }
row("the other engine: replace_null_with_default and a time") do
  schema(argument: [:v, GraphQL::Types::ISO8601Date], options: { required: false, default_value: "2020-01-01", replace_null_with_default: true }, field: { resolve_legacy_instance_method: true }, more: NEXT).execute("{ a(v: null) }")
end
row("the other engine: a default inside an input object") do
  taking(input("In", :v, GraphQL::Types::ISO8601Date, required: false, default_value: "2020-01-01"), field: { resolve_legacy_instance_method: true }, more: NEXT).execute("{ a(i: {}) }")
end
row("the first engine: a default inside an input object") do
  taking(input("In", :v, GraphQL::Types::ISO8601Date, required: false, default_value: "2020-01-01")).execute("{ a(i: {}) }")
end
row("the other engine: unauthorized_object gives a value for an enum") do
  secret = Class.new(GraphQL::Schema::EnumValue) { def authorized?(_) = false }
  shades = Class.new(GraphQL::Schema::Enum) { graphql_name("Shade") && enum_value_class(secret) && value("RED", value: 1) }
  schema(argument: [:v, shades], field: { resolve_legacy_instance_method: true }, more: -> { 
    class_exec(&NEXT)
    define_singleton_method(:unauthorized_object) { |_| "hidden" }
  }).execute("{ a(v: RED) }")
end
row("the other engine: deconstruct_keys(nil) written") do
  taking(input { def prepare = (deconstruct_keys(nil)[:v] = "written") && self }, field: { resolve_legacy_instance_method: true }, more: NEXT).execute("{ a(i: { v: 3 }) }")
end

# 9. A Relay mutation, whose arguments travel in one input object.
def relay(arguments: [:v, Integer], options: {}, base: GraphQL::Schema::RelayClassicMutation, mutation: nil, field: {}, more: nil, &body)
  body ||= ->(_) { define_method(:resolve) { |v: :absent, **rest| ($got = rest.empty? ? v : rest) && { ok: "" } } }
  change = Class.new(base) do
    graphql_name "Change"
    class_exec(&mutation) if mutation
    argument(*arguments, **options)
    field(:ok, String)
    class_exec(nil, &body)
  end
  holder = Class.new(GraphQL::Schema::Object) { graphql_name("Mutation") && field(:change, mutation: change, **field) }
  asked = Class.new(GraphQL::Schema::Object) { graphql_name("Query") && field(:b, String) }
  Class.new(GraphQL::Schema) do
    query(asked)
    mutation(holder)
    class_exec(&more) if more
  end
end
RELAY = "mutation { change(input: { v: 3 }) { ok } }"
row("Relay: control") { relay.execute(RELAY) }
row("Relay: the client's id") { relay.execute("mutation { change(input: { v: 3, clientMutationId: \"x\" }) { ok } }") }
row("Relay: extras of the class beside an argument of the name") { relay(arguments: [:path, Integer], mutation: -> { extras [:path] }) { define_method(:resolve) { |path:| ($got = path) && {} } }.execute(RELAY.sub("v: 3", "path: 3")) }
row("Relay: an input class with its own to_kwargs") do
  own = Class.new(GraphQL::Schema::InputObject) { graphql_name("BaseIn") && define_method(:to_kwargs) { super().merge(v: "own") } }
  relay(mutation: -> { input_object_class own }).execute(RELAY)
end
row("Relay: an input class with its own to_h") do
  own = Class.new(GraphQL::Schema::InputObject) { graphql_name("BaseIn") && define_method(:to_h) { super().merge(v: "own") } }
  relay(mutation: -> { input_object_class own }).execute(RELAY)
end
row("Relay: own flatten_arguments") { relay(mutation: -> { define_method(:flatten_arguments) { |inputs| super(inputs).merge(v: "own") } }).execute(RELAY) }

# 10. Values that no call of the name shows, and a validation that answers for itself.
row("a bare super after a write of the keyword") do
  base = Class.new(GraphQL::Schema::Mutation) { graphql_name("Base") && define_method(:resolve) { |v:| ($got = v) && {} } }
  relay(base:) { class_eval("def resolve(v:) = (v = v.to_s) && super") }.execute("mutation { change(v: 3) { ok } }")
end
row("an input object from coerce_isolated_input") { $got = input.coerce_isolated_input({ "v" => "3" }).v }
row("an input object from coerce_input") { $got = input.coerce_input({ "v" => "3" }, GraphQL::Query.new(schema, "{ __typename }").context).v }
row("Query.new with options from a hash") { GraphQL::Query.new(schema, "{ a(v: \"3\") }", **{ validate: false }).result }
row("a trace that answers validate itself") do
  schema(more: -> { trace_with(Module.new { define_method(:validate) { |**| { errors: [], remaining_timeout: nil } } }) }).execute("{ a(v: \"3\") }")
end
row("a validation that runs out of time") { schema(more: -> { validate_timeout 0.0000001 }).execute("{ a(v: \"3\") }") }
row("a validation with no room for errors") { schema(more: -> { validate_max_errors 0 }).execute("{ a(v: \"3\") }") }
row("a document handed on") { schema.execute(document: GraphQL.parse("{ a(v: \"3\") }")) }

pattern = Regexp.new(ARGV.fetch(0, ""))
ROWS.each do |name, block|
  next unless name.match?(pattern)

  $got = :not_called
  begin
    result = block.call
    errors = result.respond_to?(:to_h) ? result.to_h["errors"]&.first&.fetch("message", nil) : nil
  rescue StandardError, NotImplementedError => e
    errors = "#{e.class}: #{e.message.lines.first&.strip}"
  end
  puts "#{name}: #{$got.inspect[0, 60]}#{" (#{$got.class})" unless $got == :not_called}#{" | #{errors[0, 130]}" if errors}"
end
