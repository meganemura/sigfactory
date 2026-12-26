# frozen_string_literal: true

require_relative "../../lib/sigfactory"
require_relative "yield_source"
require "tmpdir"
require "fileutils"
require_relative "../../test/shop_facts"

dir = ShopFacts.dir
facts = Sigfactory::Facts.load(File.join(dir, Sigfactory::Workspace::FACTS))
loader = RBS::EnvironmentLoader.new
(facts.libraries&.loaded || []).each { loader.add(library: _1, version: nil) }
declared = Sigfactory::Declarations.read(dir, [loader])
owner = facts.namespaces.find { _1.name == "Checkout" } or raise
methods = []
decisions = []
selectors = %i[each map tap]
selectors.each do |selector|
  name = "relay_#{selector}"
  source = "def #{name}(xs); xs.#{selector} { |x| yield x }; end"
  raise source unless YieldSource.selector(source) == selector
  klass = Class.new
  klass.class_eval(source)
  receiver = selector == :tap ? "a" : ["a"]
  relay = klass.new.method(name)
  seen = []
  relay.call(receiver) { |x| seen << x }
  raise name unless seen == ["a"]
  begin
    relay.call(receiver)
    raise name
  rescue LocalJumpError => e
    raise unless e.reason == :noreason
  end
  relay.call([]) unless selector == :tap
  param = Sigfactory::Facts::Parameter.new(kind: "req", name: "xs")
  methods << Sigfactory::Facts::Method.new(name: name, singleton: false, visibility: "public", parameters: [param])
  type = selector == :tap ? "::String" : "::Array[::String]"
  decisions << Sigfactory::Parameters::Decision.new("::Checkout", name, "xs", type, nil)
end
updated = owner.with(defined_methods: owner.defined_methods + methods)
facts = facts.with(namespaces: facts.namespaces.map { _1 == owner ? updated : _1 })
text = Sigfactory::Signatures.of(facts, declared, [], [], Sigfactory::Results::NONE.with(parameters: decisions)).fetch("checkout.rbs")

def decode(text, decision)
  owners = RBS::Parser.parse_signature(text).last.select { _1.name.to_s.delete_prefix("::") == "Checkout" }
  matches = owners.flat_map(&:members).grep(RBS::AST::Members::MethodDefinition).select { _1.name.to_s == decision.method }
  return "none" unless matches.one?
  m = matches.first
  return "none" unless m.kind == :instance && m.overloads.one? && !m.overloading?
  mt = m.overloads.first.method_type
  block = mt.block
  return "none" unless block && !block.self_type && mt.type_params.empty?
  args = mt.type
  fn = block.type
  return "none" unless [args, fn].all? { |f|
    f.is_a?(RBS::Types::Function) && f.required_positionals.one? && f.optional_positionals.empty? &&
      f.trailing_positionals.empty? && !f.rest_positionals && f.required_keywords.empty? &&
      f.optional_keywords.empty? && !f.rest_keywords && f.return_type.to_s == "untyped"
  }
  return "none" unless args.required_positionals.first.type.to_s == decision.type
  tags = { "::String" => [0], "::Integer" => [1], "::String?" => [0, 2] }[fn.required_positionals.first.type.to_s]
  tags ? "(some ⟨#{block.required}, #{tags.inspect}⟩)" : "none"
end

lines = ["import YieldOutput", "open Sigfactory.YieldOutput"]
decisions.each do |decision|
  original = text.lines.find { _1.include?("def #{decision.method}:") } or raise
  raise original unless original.include?(Sigfactory::Signatures::BLOCK)
  lines << "#guard !check [0] false #{decode(text, decision)}"
  {"{ (::String) -> untyped }" => true, "?{ (::String) -> untyped }" => false,
   "{ (::Integer) -> untyped }" => false, "{ (::String?) -> untyped }" => true,
   "{ (::String, ::Integer) -> untyped }" => false, "" => false}.each do |block, ok|
    candidate = text.sub(original, original.sub(Sigfactory::Signatures::BLOCK, block))
    lines << "#guard check [0] false #{decode(candidate, decision)} == #{ok}"
  end
end
Dir.mktmpdir do |tmp|
  %w[YieldSource YieldOutput].each { FileUtils.cp(File.join(__dir__, "#{_1}.lean"), tmp) }
  file = File.join(tmp, "Replay.lean")
  File.write(file, lines.join("\n"))
  raise unless system({ "SIGFACTORY_LEAN_CACHE" => tmp }, File.expand_path("../../bin/lean-run", __dir__), "--check", file)
end
puts "3 generated blocks refused and 18 candidate checks passed"
