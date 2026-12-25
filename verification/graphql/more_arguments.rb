# frozen_string_literal: true

# More ways by which a value of another class reaches `resolve` or a reader
# of an input object, beside those of arguments_conformance.rb, whose parts
# this runs. An app is wrong where a value arrived outside its written type;
# an app that keeps or loses its types beside right values is only named so.
#   ruby -Ilib verification/graphql/more_arguments.rb <arguments_conformance.rb> [GRAPHQL_VERSION]
text = File.read(ARGV.shift)
first = text.index(/^app "/)
last = text.rindex(/^app "/)
rest = text[last..].match(/^(?:def|# |bad|module|CLASSES)/) { last + _1.begin(0) }
eval(text[0...first], TOPLEVEL_BINDING) # rubocop:disable Security/Eval
S = "Struct.new(:v).new(\"own\")"
app "right, plain", true
app "around resolve by prepend", false, before: "module Ahead\n def resolve(v:, **o) = super(v: v.to_s, **o)\nend\n", mutation: "", later: "Change.prepend(Ahead)"
app "prepend in the class", false, before: "module Ahead\n def resolve(v:, **o) = super(v: v.to_s, **o)\nend\n", mutation: "prepend Ahead"
app "a singleton on the object", false, before: "module Ahead\n def resolve(v:, **o) = super(v: v.to_s, **o)\nend\n", mutation: "def initialize(**) = super.tap { extend(Ahead) }"
app "ready? that changes the arguments", false, mutation: "def ready?(**args) = [true, args.merge(v: \"own\")]"
app "authorized? that changes them in place", false, mutation: "def authorized?(**args) = args.each_key { |k| args[k] = \"own\" } && true"
app "resolve_with_support", false, mutation: "def resolve_with_support(**args) = super(**args.merge(v: \"own\"))"
app "a prepare by a name", false, type: "Integer, prepare: :loud", mutation: "def loud(v) = v.to_s"
app "a prepare by a class", false, before: "class Loud\n def self.call(v, _) = v.to_s\nend\n", type: "Integer, prepare: Loud"
app "a prepare in the block", false, mutation: "arguments.fetch(\"v\", nil)&.prepare(:to_s)", later: "Change.arguments[\"v\"].prepare(->(v, _) { v.to_s })"
app "a scalar that coerces otherwise", false, before: "class Loud < GraphQL::Schema::Scalar\n def self.coerce_input(v, _) = v.to_s\nend\n", type: "Loud"
app "a scalar below Int", false, before: "class Loud < GraphQL::Types::Int\n def self.coerce_input(v, _) = v.to_s\nend\n", type: "Loud"
app "a coerce_input patched on Int", false, before: "class << GraphQL::Types::Int\n def coerce_input(v, _) = v.to_s\nend\n"
app "a coerce_input patched later", false, later: "GraphQL::Types::Int.define_singleton_method(:coerce_input) { |v, _| v.to_s }"
app "a coerce_input by a module", false, later: "module Loud\n def coerce_input(v, _) = v.to_s\nend\nGraphQL::Types::Int.extend(Loud)"
# Date and Time are not in the classes that the first script knows.
CLASSES_TOO = { "::Date" => Date, "::Time" => Time }.freeze
app "a time given as a text", false, type: "GraphQL::Types::ISO8601DateTime", queries: ["ShopSchema.execute('mutation { change(v: \"2020-01-01T00:00:00Z\") { ok } }')", "ShopSchema.execute('mutation($v: ISO8601DateTime!) { change(v: $v) { ok } }', variables: { 'v' => Time.now })", "ShopSchema.execute('mutation($v: ISO8601DateTime!) { change(v: $v) { ok } }', variables: { 'v' => Date.today })"]
app "a date", false, type: "GraphQL::Types::ISO8601Date", queries: ["ShopSchema.execute('mutation { change(v: \"2020-01-01\") { ok } }')", "ShopSchema.execute('mutation($v: ISO8601Date!) { change(v: $v) { ok } }', variables: { 'v' => DateTime.now })", "ShopSchema.execute('mutation($v: ISO8601Date!) { change(v: $v) { ok } }', variables: { 'v' => Time.now })"]
app "a big number", false, type: "GraphQL::Types::BigInt", queries: ["ShopSchema.execute('mutation { change(v: \"12\") { ok } }')", "ShopSchema.execute('mutation($v: BigInt!) { change(v: $v) { ok } }', variables: { 'v' => 1.5 })", "ShopSchema.execute('mutation($v: BigInt!) { change(v: $v) { ok } }', variables: { 'v' => 'x' })"]
app "JSON", false, type: "GraphQL::Types::JSON", queries: ["ShopSchema.execute('mutation { change(v: { a: 1 }) { ok } }')", "ShopSchema.execute('mutation { change(v: [1, \"a\"]) { ok } }')"]
app "a Float given a whole number", false, type: "Float", queries: ["ShopSchema.execute('mutation { change(v: 3) { ok } }')", "ShopSchema.execute('mutation($v: Float!) { change(v: $v) { ok } }', variables: { 'v' => 3 })", "ShopSchema.execute('mutation($v: Float!) { change(v: $v) { ok } }', variables: { 'v' => 3r })"]
app "a String given a symbol", false, type: "String", queries: ["ShopSchema.execute('mutation($v: String!) { change(v: $v) { ok } }', variables: { 'v' => :a })", "ShopSchema.execute('mutation($v: String!) { change(v: $v) { ok } }', variables: { 'v' => Class.new(String).new(\"a\") })"]
app "a Boolean given a text", false, type: "\"Boolean\"", queries: ["ShopSchema.execute('mutation { change(v: true) { ok } }')", "ShopSchema.execute('mutation($v: Boolean!) { change(v: $v) { ok } }', variables: { 'v' => 'true' })"]
app "an Int given a whole Float", false, queries: ["ShopSchema.execute('mutation($v: Int!) { change(v: $v) { ok } }', variables: { 'v' => 3.0 })", "ShopSchema.execute('mutation($v: Int!) { change(v: $v) { ok } }', variables: { 'v' => 2**40 })"]
app "a default of another class", false, type: "Integer, required: false, default_value: \"text\""
app "a default of a block", false, type: "Integer, required: false, default_value: [1]"
app "a default set later", false, type: "Integer, required: false", default: " nil", later: "Change.arguments[\"v\"].default_value(\"text\")"
app "another name as the keyword", false, type: "Integer, required: false", default: " nil", mutation: "argument :w, String, required: false, as: :v", queries: ["ShopSchema.execute('mutation { change(w: \"x\") { ok } }')", "ShopSchema.execute('mutation { change(v: 1) { ok } }')"]
app "an input given to the class", false, later: "Change.new(object: nil, context: nil, field: nil).resolve(v: \"own\")"
app "resolve of an unbound method", false, later: "Change.instance_method(:resolve).bind_call(Change.allocate, v: \"own\")"
app "resolve by a symbol's proc", false, later: "Change.allocate.then { |one| one.method(\"res\" \"olve\").call(v: \"own\") }"
app "a class below", false, later: "class Louder < Change\n def resolve(v:, **o) = super(v: v.to_s, **o)\nend\nLouder.allocate.resolve(v: 1)"
app "the input's instance variable", false, input: "def prepare = tap { @ruby_style_hash = { v: \"own\" } }"
app "the input's reader by define_method", false, input: "define_method(:v) { \"own\" }"
app "the input's method_missing", false, input: "undef_method(:v)\ndef method_missing(name, *) = name == :v ? \"own\" : super\ndef respond_to_missing?(*) = true"
app "the input's validates", true, type: "Integer, validates: { numericality: { greater_than: 1 } }"
app "a field's resolver_method", false, field: ", resolver_method: :own", schema: "", later: "class Changes\n def own(**) = Change.allocate.resolve(v: \"own\")\nend"
app "context that skips the check", false, queries: ["ShopSchema.execute('mutation { change(v: \"x\") { ok } }', validate: 1 > 2)", "ShopSchema.execute('mutation($v: Int!) { change(v: $v) { ok } }', variables: { 'v' => 'x' }, validate: nil)"], later: "ASK = { validate: false }"
app "a query object asked", false, queries: ["GraphQL::Query.new(ShopSchema, 'mutation { change(v: \"x\") { ok } }').result", "GraphQL::Query.new(ShopSchema, 'mutation { change(v: \"x\") { ok } }', validate: false).result"], later: "HOW = 'GraphQL::Query.new(ShopSchema, q, validate: false)'"
app "own validate of the schema", false, schema: "def self.validate(*) = []"
app "own validate of the query", false, later: "class GraphQL::Query\n def valid? = true\nend"
app "the interpreter's arguments", false, later: "class GraphQL::Execution::Interpreter::Arguments\n def keyword_arguments = super.merge(v: \"own\")\nend"
app "an analyzer that changes the text", true, schema: "max_depth 5"
# "a coerce_input patched later" stays outside its type here: the premise on the library method holds it in the whole pipeline, not in this script.
eval(text[rest..].sub(/^(CLASSES = .*)\.freeze/, "\\1.merge(CLASSES_TOO).freeze").sub(/^exit\(.*/, ""), TOPLEVEL_BINDING) # rubocop:disable Security/Eval
