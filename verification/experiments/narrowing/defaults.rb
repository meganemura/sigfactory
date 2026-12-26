# frozen_string_literal: true

# A default's literal container says nothing about the elements it may hold.
# Check the decision on omitted values and on mixed calls independently.
require "sigfactory"
require "hegel"
require "rbs/test"
require "stringio"

extend Hegel::Syntax::Methods
pmod = Sigfactory::Parameters
env = RBS::Environment.from_loader(RBS::EnvironmentLoader.new).resolve_type_names
check = RBS::Test::TypeCheck.new(self_class: Object, builder: RBS::DefinitionBuilder.new(env: env), sample_size: 100, unchecked_classes: [])
shapes = ["[]", "{}", "/abc/", "[1]", "{a: 1}", "nil"]
seen = {}
Hegel.test(seed: 27, test_cases: 100, database: nil, output: StringIO.new) do |tc|
  literal = tc.draw(sampled_from(shapes))
  keyword = tc.draw(booleans)
  mixed = tc.draw(booleans)
  key = [literal, keyword, mixed]
  next if seen.key?(key)
  signature = keyword ? "x: #{literal}" : "x = #{literal}"
  source = "class Q; def take(#{signature}) = x; end"
  methods = Sigfactory::Needs.defs("q.rb" => source)
  defaults = pmod.defaults(methods)
  parameter = Sigfactory::Facts::Parameter.new(kind: keyword ? "key" : "opt", name: "x")
  method = pmod::Method.new(owner: "::Q", name: "take", parameters: [parameter], callers: ["::Q"], open: nil)
  call = pmod::Call.new(path: "q.rb", line: 2, name: "take", kind: "typed", receiver: nil, receiver_type: nil,
                        reached: ["::Q#take"], arguments: [], keywords: {}, spread: nil)
  calls = [call]
  if mixed
    calls << (keyword ? call.with(keywords: { "x" => "::Integer" }) : call.with(arguments: [["int", "::Integer"]]))
  end
  type = pmod.send(:types, method, calls, defaults: defaults).first.last.first
  scope = Module.new
  scope.module_eval(source)
  object = scope.const_get(:Q).new
  values = [object.take]
  values << (keyword ? object.take(x: 1) : object.take(1)) if mixed
  wrong = type && values.any? { !check.value(_1, RBS::Parser.parse_type(type, require_eof: true)) }
  seen[key] = [type, !!wrong]
end
abort "missing combinations" unless seen.size == shapes.size * 4
seen.sort_by { _1.to_s }.each { |k, pair| puts [*k, *pair].join("\t") }
