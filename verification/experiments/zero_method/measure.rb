# frozen_string_literal: true

require_relative "../../semantics/ivar_checker"

# Only change the reason check. The original translation still visits
# receivers and handles the external call under the library hypothesis.
class ZeroTrial < Sigfactory::Semantics::Translator
  def core_meta_reason(node)
    return nil if node.name == :method && !node.arguments && !node.block

    super
  end
end

class Tracked < Sigfactory::Semantics::Translator
  def offsets = @offsets ||= []

  def core_meta_reason(node)
    result = super
    offsets << node.location.start_offset if result == "core_meta:method"
    result
  end
end

class WithInterpolation < ZeroTrial
  def translate_node(node, nesting)
    return super unless Prism::InterpolatedStringNode === node

    parts = node.parts.map { |part| translate_node(part, nesting) }
    parts << Sigfactory::Semantics::Lit.new(ty: :str)
    Sigfactory::Semantics::Seq.new(exprs: parts)
  end
end

def audit(src, seen, counts)
  queue = [[Prism.parse(src).value, false]]
  queue.each do |node, embedded|
    inside = embedded || Prism::EmbeddedStatementsNode === node
    node.compact_child_nodes.each { |child| queue << [child, inside] }
    next unless Prism::CallNode === node && node.name == :method
    raise if node.arguments || node.block

    counts[:syntax] += 1
    next if seen.delete(node.location.start_offset)

    raise unless embedded
    counts[:embedded_unvisited] += 1
  end
  raise unless seen.empty?
end

gamma = %w[H_lib_ivar_frame H_lib_block_self H_rails_generated]
checker = Sigfactory::Semantics::IvarChecker.new
plans = []
counts = Hash.new(0)
Dir["lib/**/*.rb"].sort.each_with_index do |file, index|
  src = File.read(file)
  stock = Tracked.new(hypotheses: gamma)
  before = stock.translate_files([src])
  counts[:files] += 1
  counts[:before] += before.havocs.size
  next unless before.havocs.any? { |h| h.reason == "core_meta:method" }

  trial = ZeroTrial.new(hypotheses: gamma)
  after = trial.translate_files([src])
  counts[:reduction] += before.havocs.size - after.havocs.size
  next unless after.havocs.empty?

  counts[:cleared] += 1
  counts[:removed] += before.havocs.size
  audit(src, stock.offsets, counts)
  strict = WithInterpolation.new(hypotheses: gamma)
  expanded = strict.translate_files([src])
  counts[:expanded_havoc] += expanded.havocs.size
  [[stock, before], [trial, after], [strict, expanded]].each_with_index do |(translator, program), stage|
    plan = checker.build_result_plan(program, hypotheses: gamma, translator: translator)
    plans << plan.merge("id" => "#{index}/#{stage}")
  end
end

predictions = {}
expanded_predictions = {}
plans.each_slice(6) do |batch|
  rows = Sigfactory::Semantics::IvarChecker.run_lean_json("plans" => batch).fetch("plans")
  raise unless rows.map { |r| r.fetch("id") }.sort == batch.map { |b| b.fetch("id") }.sort

  rows.each do |row|
    results = row.fetch("results")
    typed = results.select { |r| r.fetch("types") }
    if row.fetch("id").end_with?("/0")
      counts[:baseline] += results.size
      raise unless typed.empty?
      next
    end
    if row.fetch("id").end_with?("/2")
      counts[:expanded_typed] += typed.size
      typed.each do |result|
        key = result.values_at("klass", "method")
        raise if expanded_predictions.key?(key)

        expanded_predictions[key] = result.fetch("types")
      end
      next
    end
    counts[:results] += results.size
    counts[:gaining] += 1 unless typed.empty?
    typed.each do |result|
      key = result.values_at("klass", "method")
      raise if predictions.key?(key)

      predictions[key] = result.fetch("types")
    end
  end
end
raise unless counts[:baseline] == counts[:results]
raise unless expanded_predictions == predictions
p counts
puts "typed #{predictions.size}"
p predictions.values.tally
