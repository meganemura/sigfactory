# frozen_string_literal: true

# Holds the types that Sigfactory::GraphqlArguments and GraphqlUses give the
# arguments of GraphQL resolvers and input objects to what real queries put
# there. Each case is a small app as a text, with its queries. A process of
# its own loads it, reads it as sigfactory reads a booted app, runs the
# queries, and compares each value that `resolve` or a reader got with the
# classes read. A `typed` case must keep its types; an `open` one lets
# another value in, and must lose them.
#
#   ruby -Ilib verification/graphql/arguments_conformance.rb [GRAPHQL_VERSION]
#
# It runs outside the bundle, once the version is installed. The contract
# (verification/contracts/gems/graphql/) holds the casts themselves.
require "date"
require "logger"
require "time"
gem "graphql", *ARGV.first(1)
require "graphql"
require "sigfactory"
require "sigfactory/graphql_arguments"
require "sigfactory/graphql_uses"

GOT = [] #: Array[untyped]
RAISED = [] #: Array[String]
Case = Data.define(:name, :typed, :app, :later, :queries)
CASES = [] #: Array[untyped]

APP = <<~RUBY
  class LineInput < GraphQL::Schema::InputObject
    argument :v, Integer
    %<input>s
  end
  class Change < %<base>s
    %<mutation>s
    argument :v, %<type>s
    argument :line, LineInput, required: false%<line>s
    field :ok, String
    def resolve(v:%<default>s, line: nil) = (GOT << [:v, v]) && (line.nil? || GOT << [:line, line.v]) && {}
  end
  class Asked < GraphQL::Schema::Object
    graphql_name "Query"
    field :a, String
  end
  class Changes < GraphQL::Schema::Object
    graphql_name "Mutation"
    field :change, mutation: Change%<field>s
  end
  class ShopSchema < GraphQL::Schema
    query Asked
    mutation Changes
    allow_legacy_invalid_variable_usages(false)
    %<schema>s
  end
RUBY

PLAIN = { base: "GraphQL::Schema::Mutation", type: "Integer", default: "", mutation: "", line: "", input: "", field: "", schema: "" }.freeze
# What each app is asked: a literal and a variable of the type, one of
# another, a null, nothing, and an input object with each.
QUERIES = [
  "ShopSchema.execute('mutation { change(v: 3) { ok } }')", "ShopSchema.execute('mutation { change(v: \"3\") { ok } }')", "ShopSchema.execute('mutation { change(v: null) { ok } }')",
  "ShopSchema.execute('mutation { change { ok } }')", "ShopSchema.execute('mutation { change(v: 3, line: { v: 4 }) { ok } }')",
  "ShopSchema.execute('mutation { change(v: 3, line: { v: \"4\" }) { ok } }')", "ShopSchema.execute('mutation { change(v: 3, line: {}) { ok } }')",
  "ShopSchema.execute('mutation($v: Int!) { change(v: $v) { ok } }', variables: { 'v' => 3 })", "ShopSchema.execute('mutation($v: Int!) { change(v: $v) { ok } }', variables: { 'v' => '3' })",
  "ShopSchema.execute('mutation($v: Int = null) { change(v: $v) { ok } }')",
  "ShopSchema.execute('mutation B($v: String) { ...F } mutation A($v: Int!) { change(v: $v) { ok } } fragment F on Mutation { change(v: $v) { ok } }', variables: { 'v' => 'x' }, operation_name: 'B')"
].freeze

def app(name, typed, queries: QUERIES, later: "", before: "", **parts)
  queries = queries.map { _1.gsub(/change\(v: (.+?)\) \{ ok/, 'change(input: { v: \1 }) { ok').gsub("change { ok", "change(input: {}) { ok") } if parts[:base].to_s.include?("Relay")
  CASES << Case.new(name:, typed:, app: before + format(APP, **PLAIN, **parts), later:, queries:)
end

app "a mutation", true
app "a Relay mutation", true, base: "GraphQL::Schema::RelayClassicMutation"
app "an argument that may be left out", true, type: "Integer, required: false", default: " nil"
app "a default of the def", true, type: "Integer, required: false", default: " 5"
app "replace_null_with_default", true, type: "Integer, required: false, default_value: 7, replace_null_with_default: true"
app "a default that the cast turns to nil", true, type: "Integer, required: false, default_value: \"3\"", default: " nil"
app "ready? and authorized?", true, mutation: "def ready?(**) = true\ndef authorized?(**) = true"
app "a connection's arguments", true, field: ", connection: false"
app "an object that rescues no error of the library", true, schema: "rescue_from(KeyError) { 1 }"
app "a time limit", true, schema: "validate_timeout 5"

app "the setting for variables of another type left out", false, schema: "allow_legacy_invalid_variable_usages(nil)"
app "a prepare", false, type: "Integer, prepare: ->(v, _) { v.to_s }"
app "a loader", false, mutation: "def load_v(v) = v.to_s"
app "an argument class that casts itself", false, before: "class OwnArgument < GraphQL::Schema::Argument\n def prepare_value(*, **) = super.to_s\nend\n", mutation: "argument_class OwnArgument"
app "own call_resolve", false, mutation: "def call_resolve(args) = super(args.merge(v: \"own\"))"
app "own public_send", false, mutation: "def public_send(name, **args) = super(name, **args.merge(v: \"own\"))"
app "own load_arguments", false, mutation: "def load_arguments(args) = super.merge(v: \"own\")"
app "another resolve_method", false, mutation: "resolve_method :own\ndef own(**args) = resolve(**args.merge(v: \"own\"))"
app "an extension", false, before: "class Adds < GraphQL::Schema::FieldExtension\n def resolve(object:, arguments:, **) = yield(object, arguments.merge(v: \"own\"))\nend\n", field: ", extensions: [Adds]"
app "rescue_from with a value", false, type: "Integer, validates: { numericality: { less_than: 2 } }", schema: "rescue_from(StandardError) { |*| \"handled\" }"
app "a validator of the app's", false, before: "class Picky < GraphQL::Schema::Validator\n def validate(*) = raise(KeyError)\nend\nGraphQL::Schema::Validator.install(:picky, Picky)\n",
                                       type: "Integer, validates: { picky: {} }", schema: "rescue_from(KeyError) { |*| \"handled\" }"
app "own type_error", false, type: "Float", schema: "def self.type_error(*) = \"own\"", queries: ["ShopSchema.execute('mutation($v: Float!) { change(v: $v) { ok } }', variables: { 'v' => Float::INFINITY })", "ShopSchema.execute('mutation { change(v: 1e400) { ok } }')"]
app "a trace that answers validate", false, before: "module Lets\n def validate(**) = { errors: [], remaining_timeout: nil }\nend\n", schema: "trace_with(Lets)"
app "no room for errors", false, schema: "validate_max_errors 0"
app "a validator of the schema's with no rules", false, schema: "def self.static_validator = GraphQL::StaticValidation::Validator.new(schema: self, rules: [])"
app "own [] of the input object", false, input: "def [](key) = super.to_s"
app "own reader", false, input: "def v = self[:v].to_s"
app "own prepare of the input object", false, input: "def prepare = {}.then { Struct.new(:v).new(\"own\") }"
app "own coerce_input", false, input: "def self.coerce_input(*) = Struct.new(:v).new(\"own\")"
app "an input class with its own to_kwargs", false, base: "GraphQL::Schema::RelayClassicMutation",
                                                    before: "class OwnInput < GraphQL::Schema::InputObject\n def to_kwargs = super.merge(v: \"own\")\nend\n", mutation: "input_object_class OwnInput"
app "own flatten_arguments", false, base: "GraphQL::Schema::RelayClassicMutation", mutation: "def flatten_arguments(inputs) = super.merge(v: \"own\")"
app "an enum with a nil", false, before: "class Shade < GraphQL::Schema::Enum\n value \"NONE\", value: nil\n value \"RED\", value: 1\nend\n", type: "Shade", queries: ["ShopSchema.execute('mutation { change(v: NONE) { ok } }')"]
app "own enum_values", false, before: "class Shade < GraphQL::Schema::Enum\n value \"RED\", value: 1\n def self.enum_values(*) = super + [enum_value_class.new(\"BLUE\", value: \"blue\", owner: self)]\nend\n",
                              type: "Shade", queries: ["ShopSchema.execute('mutation { change(v: BLUE) { ok } }')"]
app "a default of the input object", false, line: ", default_value: { v: \"3\" }"
app "two definitions of the argument, whose classes join", true, before: <<~RUBY, mutation: "argument_class Versioned\nargument :v, String, version: 2", type: "Integer, version: 1", schema: "use GraphQL::Schema::Visibility",
  class Versioned < GraphQL::Schema::Argument
    def initialize(*args, version: nil, **rest, &)
      @version = version
      super(*args, **rest, &)
    end
    def visible?(context) = super && (@version.nil? || @version == (context[:version] || 1))
  end
RUBY
    queries: ["ShopSchema.execute('mutation { change(v: \"t\") { ok } }', context: { version: 2 })"]
app "a method of the library reopened", false, before: "class GraphQL::Schema::Argument\n def prepare_value(*, **) = \"own\"\nend\n"

{ "validate: false" => "ShopSchema.execute('mutation { change(v: \"3\") { ok } }', validate: false)",
  "options from a hash" => "ShopSchema.execute('mutation { change(v: \"3\") { ok } }', **{ 'validate' => false }.transform_keys(&:to_sym))",
  "validate= of a query" => "GraphQL::Query.new(ShopSchema, 'mutation { change(v: \"3\") { ok } }').tap { |query| query.validate = false }.result",
  "a validator of the query's own" => "GraphQL::Query.new(ShopSchema, 'mutation { change(v: \"3\") { ok } }', static_validator: GraphQL::StaticValidation::Validator.new(schema: ShopSchema, rules: [])).result",
  "a call of resolve" => "Change.allocate.resolve(v: \"own\")",
  "resolve by a name" => "Change.allocate.public_send(:resolve, v: \"own\")",
  "call_resolve" => "Change.new(object: nil, context: GraphQL::Query.new(ShopSchema, '{ a }').context, field: nil).call_resolve({ v: \"own\" })",
  "coerce_isolated_input" => "GOT << [:line, LineInput.coerce_isolated_input({ \"v\" => \"3\" }).v]",
  "new of the input object" => "GOT << [:line, LineInput.new(nil, ruby_kwargs: { v: \"own\" }, context: nil, defaults_used: nil).v]",
  "a declaration after the boot" => "[Change.remove_argument(Change.all_argument_definitions.find { _1.keyword == :v }), Change.argument(:v, String), ShopSchema.execute('mutation { change(v: \"t\") { ok } }')]",
  "the setting turned on after the boot" => "[ShopSchema.allow_legacy_invalid_variable_usages(nil), #{QUERIES.last}]" }.each { |name, code| app(name, false, later: "class Later\n  def run = #{code}\nend\n", queries: ["Later.new.run"]) }

CLASSES = { "::Integer" => Integer, "::Float" => Float, "::String" => String }.freeze

# What sigfactory would write for the keyword and the reader: the classes,
# or nil and why.
def read(one)
  facts = Sigfactory::GraphqlArguments.read
  texts = { "app.rb" => one.app, "later.rb" => one.later }
  boot = Sigfactory::ClosedWorld.boot(texts, Set.new, Sigfactory::Redefined.definitions(texts))
  last = ->(names) { names.to_set { |name| name.split("::").last } }
  writes = Sigfactory::FormWrites::Known.new(ran: Set["app.rb"], boot:, mixed: Set.new, family: last.(facts[:family]), held: last.(facts[:family]) | ["Later"], declaring: last.(facts[:declaring]))
  uses = Sigfactory::GraphqlUses.of(texts, Sigfactory::GraphqlUses::Known.new(writes:, schemas: last.(facts[:schemas]), inputs: last.(facts[:readers].map { _1[:owner] })))
  { v: facts[:arguments].find { _1[:owner] == "Change" && _1[:name] == "v" }, line: facts[:readers].find { _1[:owner] == "LineInput" && _1[:name] == "v" } }.to_h do |key, row|
    keys = ["any", "argument v", *(key == :v ? ["resolve v", "resolve any"] : ["inputs"])]
    why = facts[:broken] || row[:reason] || uses.values_at(*keys).compact.first
    why ||= facts[:unchecked] || uses["nil"] unless row[:empty] || row[:absent]
    default = uses["default Change#v"] if key == :v && row[:absent]
    reads = [*row[:reads], *default].uniq
    [key, { reads: why ? nil : reads - ["nil"], nil: row[:empty] || row[:absent], why: }]
  end
end

def held?(type, value) = value.nil? ? type[:nil] : type[:reads].any? { _1 == "bool" ? [true, false].include?(value) : CLASSES.fetch(_1) === value }

# A query that the library refuses with an error of its own is an answer too.
def asked(query)
  eval(query, TOPLEVEL_BINDING) # rubocop:disable Security/Eval
rescue StandardError => e
  RAISED << "#{e.class}: #{e.message.lines.first}"
end

# One case in the process that loaded it: the verdict and what it saw.
def verdict(one)
  $stderr.reopen(File::NULL)
  eval(one.app, TOPLEVEL_BINDING, "app.rb") # rubocop:disable Security/Eval
  GraphQL::Schema.default_logger(Logger.new(IO::NULL))
  types = read(one)
  eval(one.later, TOPLEVEL_BINDING, "later.rb") # rubocop:disable Security/Eval
  one.queries.each { |query| asked(query) }
  wrong = GOT.reject { |key, value| types[key][:reads].nil? || held?(types[key], value) }
  return [false, "a value outside its type: #{wrong.uniq.inspect}"] if wrong.any?
  return [false, "nothing arrived: #{RAISED.uniq.first(2)}"] if GOT.empty?

  kept = types.select { |_, type| type[:reads] }.keys
  return [kept.size == 2, "lost #{types.filter_map { |key, type| "#{key}: #{type[:why]}" if type[:why] }.join(", ")}"] if one.typed

  [kept.size < 2, "both kept their types, with #{GOT.uniq.inspect}"]
end

bad = CASES.reject do |one|
  reader, writer = IO.pipe
  pid = fork do
    ok, said = verdict(one)
    writer.write(ok ? "ok" : said)
  rescue StandardError, ScriptError => e
    writer.write("#{e.class}: #{e.message.lines.first} #{e.backtrace.first}")
  ensure
    writer.close
    exit!(0)
  end
  writer.close
  said = reader.read
  Process.wait(pid)
  puts "#{said == "ok" ? "ok  " : "FAIL"} #{one.name}#{": #{said}" unless said == "ok"}"
  said == "ok"
end
puts "graphql #{GraphQL::VERSION}: #{CASES.size} apps, #{bad.size} wrong"
exit(bad.empty? && CASES.any? ? 0 : 1)
