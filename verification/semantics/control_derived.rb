# frozen_string_literal: true

require_relative "compare_derived"

# Evaluate a damaged copy in a separate namespace. A refusal on both
# sides cannot demonstrate that the comparison observes a changed answer.
mod = Module.new
file = File.join(__dir__, "derived.rb")
broken = File.read(file).sub('"::Integer"', '"::String"')
mod.module_eval(broken, file)
mod.module_eval(File.read(File.join(__dir__, "plan_reader.rb")), File.join(__dir__, "plan_reader.rb"))
plans = CompareDerived.plans_for("class Cart; def add; @count = 1; end; def price; 7; end; end")
expected = CompareDerived.lean_answers(plans)
raise "normal generation differs" unless plans.map { PlanReader.run(_1) } == expected

actual = plans.map { mod::PlanReader.run(_1) }
changes = expected.flatten.zip(actual.flatten).count { |a, b| a && b && a != b }
raise "missed a damaged mapping" if changes.zero?
puts "Detected #{changes} damaged answers"

# These literal tags look like RBS aliases, but have no such declarations.
%w[/a/ 1.5 [] {} 1..2].each do |value|
  source = "class Cart; def price; #{value}; end; def add; @x = #{value}; end; end"
  CompareDerived.plans_for(source).each do |plan|
    answers = PlanReader.run(plan)
    raise "unresolved type for #{value}" if answers.empty? || answers.any?
  end
end
gamma = ["H_checker_site"]
translator = Sigfactory::Semantics::Translator.new(hypotheses: gamma, site_types: { "1:@x" => "::Integer" })
program = translator.translate("class Cart; def add; @x = 1; end; end")
plan = Sigfactory::Semantics::IvarChecker.new.build_plan(program, hypotheses: gamma)
raise "unresolved site type" unless PlanReader.run(plan) == [nil]

require "rbs"
require_relative "../../lean_to_ruby/graph"
require_relative "../../lean_to_ruby/signatures"

names = %w[Bool Nil Void Untyped Top Bot Self Instance Class Option Array Integer String Data Cart Stock Symbol True False Hash List Type]
layouts = names.map { |name| ["Shop.#{name}", [["Shop.#{name}.mk", [], []]]] }
signatures = LeanToRuby::Graph.new("Shop", layouts, []).signatures("Inventory")
RBS::Parser.parse_signature(signatures)
raise "duplicate option alias" unless signatures.scan(/type option\b/).size == 1

begin
  aliases = [["Shop.XY", [["Shop.First", [], []]]], ["Shop.Xy", [["Shop.Second", [], []]]]]
  LeanToRuby::Graph.new("Shop", aliases, []).signatures("Inventory")
  raise "aliased layouts accepted"
rescue LeanToRuby::Unsupported
  puts "rejected duplicate layout aliases"
end
