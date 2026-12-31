# frozen_string_literal: true

require_relative "../../semantics/ivar_checker"
require_relative "screen"

class Trial < Sigfactory::Semantics::Translator
  def core_meta_reason(node)
    return nil if node.name == :method && !node.arguments && !node.block

    super
  end
end

# Mirror the null row of CoreRubyCheck.runResultPlan. A format change
# should fail the full-row comparison even if type sets still agree.
def unknown_row(query, digest)
  provenance = {
    "rule" => "result", "theorem" => "Sigfactory.CoreRuby.inferResultType_sound",
    "axioms" => %w[propext Classical.choice Quot.sound], "hypotheses" => [], "sites" => [],
    "lean_digest" => digest
  }
  { "klass" => query.fetch("klass"), "method" => query.fetch("method"),
    "rule" => "result", "types" => nil, "provenance" => provenance }
end

def measure_batch(plans, metadata, totals)
  return if plans.empty?

  digest = Sigfactory::Semantics::IvarChecker.lean_digest
  rows = Sigfactory::Semantics::IvarChecker.run_lean_json("plans" => plans).fetch("plans")
  narrowed = plans.map do |plan|
    screen = metadata.fetch(plan.fetch("id")).last
    queries = plan.fetch("queries").select { |q| screen.include?(q.values_at("klass", "method")) }
    plan.merge("queries" => queries)
  end
  replay = Sigfactory::Semantics::IvarChecker.run_lean_json("plans" => narrowed).fetch("plans")
  answers = replay.to_h { |r| [r.fetch("id"), r.fetch("results")] }
  original = plans.to_h { |plan| [plan.fetch("id"), plan.fetch("queries")] }
  rows.each do |row|
    group, exact, coarse, screen = metadata.delete(row.fetch("id")) { raise }
    results = row.fetch("results")
    all = results.map { |r| r.values_at("klass", "method") }.to_set
    typed = results.filter_map { |r| r.values_at("klass", "method") if r.fetch("types") }.to_set
    raise unless typed.subset?(screen)

    retained = answers.delete(row.fetch("id")) { raise }
    offset = 0
    restored = original.fetch(row.fetch("id")).map do |query|
      if screen.include?(query.values_at("klass", "method"))
        offset += 1
        retained.fetch(offset - 1)
      else
        unknown_row(query, digest)
      end
    end
    raise unless offset == retained.size && restored == results

    both = exact.empty? || screen.empty? ? Set.new : all
    { all: all, coarse: coarse ? all : Set.new, file: both, tail: screen, same: screen & exact }.each do |policy, keep|
      counts = totals[[group, policy]]
      counts[0] += 1 unless keep.empty?
      counts[1] += keep.size
      counts[2] += (typed & keep).size
      counts[3] += (typed - keep).size
    end
  end
  raise unless metadata.empty? && answers.empty?
  plans.clear
end

gamma = %w[H_lib_ivar_frame H_lib_block_self H_rails_generated]
checker = Sigfactory::Semantics::IvarChecker.new
plans = []
metadata = {}
totals = Hash.new { |h, k| h[k] = [0, 0, 0, 0] }
population = Hash.new(0)
Dir["lib/**/*.rb"].sort.each_with_index do |file, index|
  source = File.read(file)
  translator = Sigfactory::Semantics::Translator.new(hypotheses: gamma)
  program = translator.translate_files([source])
  group = :ordinary
  unless program.havocs.empty?
    next unless program.havocs.map(&:reason).uniq == ["core_meta:method"]

    translator = Trial.new(hypotheses: gamma)
    program = translator.translate_files([source])
    group = :conditional
  end
  population[group] += 1
  plan = checker.build_result_plan(program, hypotheses: gamma, translator: translator)
  keys = plan.fetch("queries").map { |q| q.values_at("klass", "method") }.to_set
  exact = translator.exact_results & keys
  owners = plan.fetch("program").fetch("classes").take(program.classes.size)
  coarse = !exact.empty? && owners.any? do |owner|
    owner.fetch("methods").any? { |m| Screen.viable?(m.fetch("body")) }
  end
  metadata[index.to_s] = [group, exact, coarse, Screen.candidates(plan)]

  plans << plan.merge("id" => index.to_s)
  measure_batch(plans, metadata, totals) if plans.size >= 16
end
measure_batch(plans, metadata, totals)
p population
totals.sort.each { |key, values| puts (key + values).join(" ") }
