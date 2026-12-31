# frozen_string_literal: true

require_relative "shop_parent"

# Two exact source shapes and two user declarations. Each experiment
# specializes just one constructor. The contract is not inferred from calls.
root = File.expand_path("../../test/fixture/shop", __dir__)
texts = Dir.glob("app/**/*.rb", base: root).to_h { |path| [path, File.read(File.join(root, path))] }
signature = "sig/values.rbs"
declarations = RBS::Parser.parse_signature(File.read(File.join(root, signature))).last
plans = []
[["Money", "money", "cents"], ["TypedId", "typed_id", "value"]].each do |owner, file, param|
  path = "app/models/#{file}.rb"
  parsed = Prism.parse(texts.fetch(path))
  raise "unreadable model" unless parsed.success?
  classes = parsed.value.statements.body.grep(Prism::ClassNode).select { _1.constant_path.slice == owner }
  raise "ambiguous class" unless classes.one?
  definitions = classes.first.body.body.grep(Prism::DefNode).select { _1.name == :initialize }
  raise "unexpected constructor" unless definitions.one? && definitions.first.slice ==
    "def initialize(#{param})\n    @#{param} = #{param}\n  end"

  matches = declarations.select { _1.name.to_s == owner }
  raise "ambiguous signature" unless matches.one?
  methods = matches.first.members.grep(RBS::AST::Members::MethodDefinition).select { _1.name == :initialize }
  raise "unexpected promise" unless methods.one? && methods.first.kind == :instance &&
    methods.first.location.source == "def initialize: (Integer #{param}) -> void"

  plan = ShopParent.plans(texts, base: ["H_lib_ivar_frame"]).first.first
  raise "baseline changed" if Sigfactory::PlanReader.run(plan).any?
  plans << JSON.parse(JSON.generate(plan))
  rows = plan.dig("program", "classes").select { _1.fetch("name") == owner }
  raise "multiple classes" unless rows.one?
  constructors = rows.first.fetch("methods").select { _1.fetch("name") == "initialize" }
  raise "multiple constructors" unless constructors.one?
  writes = constructors.first.dig("body", "exprs")
  raise "unexpected copy" unless writes == [
    { "tag" => "ivar_write", "name" => "@#{param}", "rhs" => { "tag" => "lit", "ty" => "unknown" } }
  ]
  promise = "H_argument_is_core_int:#{signature}:#{methods.first.location.start_line}:#{owner}#initialize"
  writes.first["rhs"] = { "tag" => "lit", "ty" => "int" }
  plan.dig("program", "top_level") << { "tag" => "ext", "hyps" => [promise], "recv" => nil, "args" => [], "blk" => nil }
  raise "accepted without promise" if Sigfactory::PlanReader.run(plan).any?
  plans << plan
  specialized = plan.merge("hypotheses" => plan.fetch("hypotheses") + [promise])
  plans << specialized
  answers = specialized.fetch("queries").zip(Sigfactory::PlanReader.run(specialized)).select(&:last)
  expected = [{ "klass" => owner, "canon" => owner, "ivar" => "@#{param}" }, "nil | ::Integer"]
  raise "changed unrelated answer or lost nil" unless answers == [expected]
  type = RBS::Parser.parse_type(answers.first.last, require_eof: true)
  raise "RBS round trip failed" unless type.to_s == expected.last
  puts JSON.generate(promise:, path:, line: definitions.first.location.start_line + 1,
    hypotheses: specialized.fetch("hypotheses"), answers:)
end
CompareDerived.compare("Shop constructor promises", plans)
