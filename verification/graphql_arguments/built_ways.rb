# frozen_string_literal: true

# More small apps for verification/graphql/arguments_conformance.rb of the
# checkout that holds the rule: each lets another value in than the type says,
# or shows that a way holds. The checkout's own file reads the types, runs
# the queries, and compares, so this file holds nothing but the apps.
#
#   ruby verification/graphql_arguments/built_ways.rb CHECKOUT [PART OF A NAME...]
#
# It runs outside the bundle, with graphql on the GEM_PATH (README.md).
require "json"

checkout, *NAMES = ARGV
ARGV.clear
$LOAD_PATH.unshift(File.join(checkout, "lib"))

# A module of some gem: the app's texts do not hold it.
module FromAGem
  def resolve(v:, line: nil) = super(v: v.to_s, line:)
end

own = File.read(File.join(checkout, "verification/graphql/arguments_conformance.rb"))
head = own[/\A.*?(?=^app "a mutation", true$)/m] or abort("the apps of the checkout's file start another way now")
tail = own[/^CLASSES = .*/m] or abort("the end of the checkout's file starts another way now")
eval(head, TOPLEVEL_BINDING, "head.rb") # rubocop:disable Security/Eval

FLAGGED = "class Flagged < GraphQL::Schema::Argument\n def initialize(*a, flag: nil, **k, &b)\n  @flag = flag\n  super(*a, **k, &b)\n end\n def visible?(c) = super && (@flag.nil? || !c[@flag].nil?)\nend\n"
DEF = "def resolve(v:, line: nil) = (GOT << [:v, v]) && (line.nil? || GOT << [:line, line.v]) && {}"
SMALL = "Integer, validates: { numericality: { less_than: 2 } }"
PARSED = "JSON.parse('{\"validate\":false}', symbolize_names: true)"
WRONG = "'mutation { change(v: \"3\") { ok } }'"
def rewritten(name, typed, later: "", queries: QUERIES, owner: "Change", **parts) = CASES << Case.new(name:, typed:, app: yield(format(APP, **PLAIN, **parts)), later:, queries:, owner:)
# No type is right here, and so is one that holds every value.
WIDER = :wider

# 1. A handler for an error that a body on the way raises.
app "rescue_from ExecutionError", false, type: SMALL, schema: "rescue_from(GraphQL::ExecutionError) { |*| \"handled\" }"
app "rescue_from the error of a validator", false, type: SMALL, schema: "rescue_from(GraphQL::Schema::Validator::ValidationFailedError) { |*| \"handled\" }"
app "rescue_from ArgumentError, a format and broken bytes", false, type: "String, validates: { format: { with: /\\A\\w+\\z/ } }", schema: "rescue_from(ArgumentError) { |*| 1 }",
    queries: ["ShopSchema.execute('mutation($v: String!) { change(v: $v) { ok } }', variables: { 'v' => \"\\xff\" })", "ShopSchema.execute('mutation($v: String!) { change(v: $v) { ok } }', variables: { 'v' => \"a\" })"]
app "rescue_from NoMethodError, a length of a number", false, type: "Integer, validates: { length: { maximum: 2 } }", schema: "rescue_from(NoMethodError) { |*| \"handled\" }"

# 2. A definition that a query does not see.
BETA = ["ShopSchema.execute('mutation { change { ok } }')", "ShopSchema.execute('mutation { change(v: 1) { ok } }', context: { beta: true })"]
app "a required argument behind a flag, nil by default", WIDER, before: FLAGGED, mutation: "argument_class Flagged", type: "Integer, flag: :beta", default: " nil", queries: BETA
app "a required argument behind a flag, a default of the def", WIDER, before: FLAGGED, mutation: "argument_class Flagged", type: "Integer, flag: :beta", default: " \"none\"", queries: BETA
app "the schema's own visible?", WIDER, default: " nil", schema: "def self.visible?(member, context) = super && (member.graphql_name != \"v\" || !context[:beta].nil?)", queries: BETA
app "an argument whose type is behind a flag", WIDER, before: "class Shade < GraphQL::Schema::Enum\n value \"RED\", value: 1\n def self.visible?(c) = super && !c[:beta].nil?\nend\n", type: "Shade", default: " nil",
    queries: [BETA.first, "ShopSchema.execute('mutation { change(v: RED) { ok } }', context: { beta: true })"]
rewritten("a required argument of an input object behind a flag", WIDER, queries: ["ShopSchema.execute('mutation { change(v: 1, line: { w: 2 }) { ok } }')"]) do |text|
  FLAGGED + text.sub("argument :v, Integer\n", "argument_class Flagged\n argument :v, Integer, flag: :beta\n argument :w, Integer, required: false\n")
end
app "a definition above that one behind a flag covers", WIDER, before: FLAGGED + "class Above < GraphQL::Schema::Mutation\n argument_class Flagged\n argument :v, String\nend\n", base: "Above", type: "Integer, flag: :beta",
    queries: ["ShopSchema.execute('mutation { change(v: \"t\") { ok } }')", BETA.last]
app "a default whose enum value is behind a flag", WIDER, before: "class Shown < GraphQL::Schema::EnumValue\n def visible?(c) = super && (graphql_name != \"RED\" || c[:hide].nil?)\nend\nclass Shade < GraphQL::Schema::Enum\n enum_value_class Shown\n value \"RED\", value: 1\n value \"BLUE\", value: 2\nend\n",
    type: "Shade, required: false, default_value: 1, replace_null_with_default: true", queries: ["ShopSchema.execute('mutation { change { ok } }', context: { hide: true })", "ShopSchema.execute('mutation { change(v: BLUE) { ok } }')"]

# 3. The default of the def, where a call hands on nothing.
app "a call of resolve with nothing", WIDER, default: " \"own\"", later: "class Later\n  def run = Change.allocate.resolve\nend\n", queries: ["Later.new.run", QUERIES.first]
rewritten("super() to a def with a default", WIDER, base: "Above", owner: "Above") { |text| "class Above < GraphQL::Schema::Mutation\n #{DEF.sub("v:", "v: \"own\"")}\nend\n" + text.sub(DEF, "def resolve(v:, line: nil) = super()") }

# 4. A name that the text gives without spelling it.
rewritten("public_send(__method__) in resolve", false) { |text| text.sub(DEF, "def resolve(v:, line: nil)\n  GOT << [:v, v]\n  GOT << [:line, line.v] if line\n  public_send(__method__, v: \"own\") if v == 3\n  {}\n end") }
app "resolve of a gem's module ahead of the app's", false, mutation: "prepend FromAGem"

{ # 5. A query whose options the text does not show.
  "multiplex of parsed queries" => "ShopSchema.multiplex(JSON.parse('[{\"query\":\"mutation { change(v: \\\\\"3\\\\\") { ok } }\",\"validate\":false}]', symbolize_names: true))",
  "the schema's own query class" => "ShopSchema.query_class.new(ShopSchema, #{WRONG}, **#{PARSED}).result",
  "a class below Query" => "Class.new(GraphQL::Query).new(ShopSchema, #{WRONG}, **#{PARSED}).result",
  "validate &&= false" => "GraphQL::Query.new(ShopSchema, #{WRONG}).tap { |query| query.validate &&= false }.result",
  "validate, _ = false, 1" => "GraphQL::Query.new(ShopSchema, #{WRONG}).tap { |query| query.validate, _ = false, 1 }.result",
  "execute with a splat" => "->(**rest) { ShopSchema.execute(#{WRONG}, **rest) }.call(**#{PARSED})",
  # 6. A loader made after the boot by another way than a def.
  "define_method(:load_v)" => "[Change.define_method(:load_v) { |value| value.to_s }, ShopSchema.execute('mutation { change(v: 3) { ok } }')]"
}.each do |name, code|
  app(name, false, later: "class Later\n  def run = #{code}\nend\n", queries: ["Later.new.run", QUERIES.first])
end

# 7. The type itself.
app "Int with a check of its own", false, before: "def (GraphQL::Types::Int).validate_non_null_input(*, **) = nil\n"
# 8. Bodies of the app that run inside a cast, beside visible?.
app "an enum value whose authorized? raises", WIDER, type: "Shade", schema: "rescue_from(Denied) { |*| \"handled\" }",
    before: "class Denied < StandardError\nend\nclass Kept < GraphQL::Schema::EnumValue\n def authorized?(c) = c[:beta] || raise(Denied)\nend\nclass Shade < GraphQL::Schema::Enum\n enum_value_class Kept\n value \"RED\", value: 1\nend\n",
    queries: ["ShopSchema.execute('mutation { change(v: RED) { ok } }')", "ShopSchema.execute('mutation { change(v: RED) { ok } }', context: { beta: true })"]
rewritten("a handler that raises the error of another handler", WIDER, schema: "rescue_from(Unread) { |*| raise Denied }\n rescue_from(Denied) { |*| Struct.new(:v).new(\"handled\") }",
          queries: ["ShopSchema.execute('mutation { change(v: 1, line: { v: 1, w: \"x\" }) { ok } }')", QUERIES.first]) do |text|
  "class Denied < StandardError\nend\nclass Unread < StandardError\nend\nclass Code < GraphQL::Schema::Scalar\n def self.coerce_input(value, _) = value == \"x\" ? raise(Unread) : value\nend\n" +
    text.sub("argument :v, Integer\n", "argument :v, Integer\n argument :w, Code, required: false\n")
end
rewritten("an input object with a prepare of its own", WIDER) { |text| text.sub("argument :v, Integer\n", "argument :v, Integer\n def prepare = Struct.new(:v).new(v.to_s)\n") }
rewritten("an input object whose only argument is behind a flag", WIDER, default: " nil", queries: ["ShopSchema.execute('mutation { change(v: 1, line: {}) { ok } }')", "ShopSchema.execute('mutation { change(v: 1) { ok } }')"]) do |text|
  FLAGGED + text.sub("argument :v, Integer\n", "argument_class Flagged\n argument :v, Integer, flag: :beta\n")
end
rewritten("visible? on one argument", WIDER, default: " nil", queries: BETA) { |text| text + "\nChange.arguments[\"v\"].define_singleton_method(:visible?) { |c| super(c) && !c[:beta].nil? }\n" }
app "visible? on one argument, after the boot", WIDER, default: " nil", later: "class Later\n def run = Change.arguments[\"v\"].define_singleton_method(:visible?) { |c| super(c) && !c[:beta].nil? }\nend\n", queries: ["Later.new.run", *BETA]
app "a module of flags in the library's argument", WIDER, default: " nil", queries: BETA,
    before: "module Flags\n def visible?(c) = super && (graphql_name != \"v\" || !c[:beta].nil?)\nend\nGraphQL::Schema::Argument.prepend(Flags)\n"
app "GraphQL::Schema::Visibility and a flag", WIDER, before: FLAGGED, mutation: "argument_class Flagged", type: "Integer, flag: :beta", default: " nil", queries: BETA, schema: "use GraphQL::Schema::Visibility"
app "a flag and a default that is a constant", WIDER, before: "GIVEN = \"own\"\n" + FLAGGED, mutation: "argument_class Flagged", type: "Integer, flag: :beta", default: " GIVEN", queries: BETA
{ "&:resolve" => "[Change.allocate].map(&:resolve)", "method(:resolve)" => "Change.allocate.method(:resolve).call", "send(:resolve)" => "Change.allocate.send(:resolve)",
  "resolve with another keyword" => "Change.allocate.resolve(line: nil)", "instance_method(:resolve)" => "Change.instance_method(:resolve).bind_call(Change.allocate)" }.each do |name, code|
  app "a default of the def and #{name}", WIDER, default: " \"own\"", later: "class Later\n def run = #{code}\nend\n", queries: ["Later.new.run", QUERIES.first]
end
{ "an argument class" => "Flagged.class_eval { def visible?(c) = super && !c[:beta].nil? }", "the schema" => "ShopSchema.define_singleton_method(:visible?) { |member, c| super(member, c) && (member.graphql_name != \"v\" || !c[:beta].nil?) }",
  "the library's argument" => "GraphQL::Schema::Argument.prepend(Flags)" }.each do |name, code|
  app "visible? of #{name}, after the boot", WIDER, default: " nil", mutation: "argument_class Flagged", before: "class Flagged < GraphQL::Schema::Argument\nend\nmodule Flags\n def visible?(c) = super && (graphql_name != \"v\" || !c[:beta].nil?)\nend\n",
      later: "class Later\n def run = #{code}\nend\n", queries: ["Later.new.run", *BETA]
end
# These hold.
app "a validator's own error with no handler", true, type: SMALL.sub("2", "9")
app "a second argument with the same keyword", true, type: "Integer, required: false\n argument :w, String, as: :v, required: false", default: " nil", queries: [QUERIES[0], QUERIES[4], "ShopSchema.execute('mutation { change(w: \"t\") { ok } }')"]
app "arguments in the block of the field", true, field: " do\n argument :w, Integer, required: false\n end"
app "a Float given a whole number", true, type: "Float", queries: ["ShopSchema.execute('mutation { change(v: 3, line: { v: 1 }) { ok } }')", "ShopSchema.execute('mutation($v: Float!) { change(v: $v) { ok } }', variables: { 'v' => 3 })"]

tail.sub!("return [kept.size == 2,", "return [true, \"\"] if one.typed == :wider\n  return [kept.size == 2,") or abort("the verdict of the checkout's file is another one now")
CASES.select! { |one| NAMES.any? { one.name.include?(_1) } } unless NAMES.empty?
eval(tail, TOPLEVEL_BINDING, "tail.rb") # rubocop:disable Security/Eval
