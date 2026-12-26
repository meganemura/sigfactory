# frozen_string_literal: true

require_relative "../../lib/sigfactory"
require "tmpdir"
require "fileutils"
require_relative "../../test/shop_facts"

dir = ShopFacts.dir
facts = Sigfactory::Facts.load(File.join(dir, Sigfactory::Workspace::FACTS))
loader = RBS::EnvironmentLoader.new
(facts.libraries&.loaded || []).each { loader.add(library: _1, version: nil) }
declared = Sigfactory::Declarations.read(dir, [loader])
engine = Sigfactory::Parameters
owner = facts.namespaces.find { _1.name == "Checkout" } or raise
decisions = []
cases = {}
methods = %w[req opt post].product([false, true]).map.with_index do |(kind, nullable), i|
  name = "sample_slot_#{i}"
  params = [Sigfactory::Facts::Parameter.new(kind: kind == "req" ? "req" : "opt", name: "x")]
  params << Sigfactory::Facts::Parameter.new(kind: "req", name: "z") if kind == "post"
  target = engine::Method.new("::Checkout", name, params, [], false, [])
  calls = (nullable ? ["::String", "nil"] : ["::String"]).map do |type|
    args = [["literal", type]]
    args << ["literal", "::Integer"] if kind == "post"
    engine::Call.new("fixture", 1, name, "", nil, nil, [], args, {}, nil)
  end
  engine.types(target, calls).each do |key, (type, reason)|
    raise reason unless type
    decisions << engine::Decision.new("::Checkout", name, key, type, nil)
  end
  cases[name] = [kind, nullable]
  Sigfactory::Facts::Method.new(name: name, singleton: false, visibility: "private", parameters: params)
end
updated = owner.with(defined_methods: owner.defined_methods + methods)
facts = facts.with(namespaces: facts.namespaces.map { _1 == owner ? updated : _1 })
files = Sigfactory::Signatures.of(facts, declared, [], [], Sigfactory::Results::NONE.with(parameters: decisions))

def decode(text, name)
  decls = RBS::Parser.parse_signature(text).last.select { _1.name.to_s.delete_prefix("::") == "Checkout" }
  members = decls.flat_map(&:members).grep(RBS::AST::Members::MethodDefinition).select { _1.name.to_s == name }
  return "none" unless members.one?
  m = members.first
  return "none" unless m.kind == :instance && m.visibility == :private && !m.overloading? && m.overloads.one?
  mt = m.overloads.first.method_type
  fn = mt.type
  return "none" unless mt.type_params.empty? && !mt.block&.required && fn.is_a?(RBS::Types::Function)
  return "none" if fn.rest_positionals || fn.rest_keywords || fn.trailing_positionals.any? ||
                   fn.required_keywords.any? || fn.optional_keywords.any?
  args = fn.required_positionals + fn.optional_positionals
  return "none" unless args.one? && args.first.name.to_s == "x"
  tags = { "::String" => [0], "::String | nil" => [0, 1], "::String?" => [0, 1] }[args.first.type.to_s]
  tags ? "(some ⟨#{fn.optional_positionals.one?}, #{tags.inspect}⟩)" : "none"
end

lines = ["import CallerOutput", "open Sigfactory.CallerOutput"]
text = files.fetch("checkout.rbs")
cases.each do |name, (kind, nullable)|
  calls = nullable ? "[.supplied [0], .supplied [1]]" : "[.supplied [0]]"
  expr = "check #{kind != 'req'} #{calls}"
  decoded = decode(text, name)
  if kind == "post"
    raise name unless decoded == "none" && text.include?("def #{name}: (*untyped)")
  end
  lines << "#guard #{expr} #{decoded} == #{kind != 'post'}"
  next if kind == "post"
  ["?::String", "::String", "?::String?", "::String?"].each do |replacement|
    changed = text.sub(/def #{name}: \(.*? x\)/, "def #{name}: (#{replacement} x)")
    same = replacement.start_with?("?") == (kind == "opt") && replacement.end_with?("?") == nullable
    lines << "#guard #{expr} #{decode(changed, name)} == #{same}"
  end
end
Dir.mktmpdir do |tmp|
  %w[Positionals ParameterPositions CallerUnion CallerOutput].each { FileUtils.cp(File.join(__dir__, "#{_1}.lean"), tmp) }
  file = File.join(tmp, "Replay.lean")
  File.write(file, lines.join("\n"))
  raise unless system({ "SIGFACTORY_LEAN_CACHE" => tmp }, File.expand_path("../../bin/lean-run", __dir__), "--check", file)
end
puts "4 emitted slots, 2 fallbacks, 16 substitutions passed"
