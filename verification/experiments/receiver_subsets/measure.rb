# frozen_string_literal: true

require_relative "sites"

# Reuse plans only for masks selecting identical offsets in the same file.
def run_batch(plans, links)
  return if plans.empty?

  rows = Sigfactory::Semantics::IvarChecker.run_lean_json("plans" => plans).fetch("plans")
  rows.each do |row|
    results = row.fetch("results")
    typed = results.filter_map do |result|
      result.values_at("klass", "method", "types") if result.fetch("types")
    end
    links.delete(row.fetch("id")) { raise }.each { |entry| entry.push(results.size, typed) }
  end
  raise unless links.empty?
  plans.clear
end

def measure
  gamma = %w[H_lib_ivar_frame H_lib_block_self H_rails_generated]
  checker = Sigfactory::Semantics::IvarChecker.new
  plans = []
  links = {}
  files = []
  Dir["lib/**/*.rb"].sort.each do |path|
    source = File.read(path)
    stock = Sigfactory::Semantics::Translator.new(hypotheses: gamma).translate_files([source])
    next unless stock.havocs.map(&:reason).uniq == ["core_meta:method"]

    visitor = ReceiverSites.new
    tree = Prism.parse(source)
    raise unless tree.success?
    visitor.visit(tree.value)
    groups = visitor.groups
    cells = Array.new(16)
    files << cells
    selections = (0...16).group_by { |mask| groups.select { |_, bit| (bit & mask).positive? } }
    selections.each do |sites, masks|
      trial = SubsetTrial.new(hypotheses: gamma)
      trial.sites = sites
      program = trial.translate_files([source])
      id = "#{files.size}/#{masks.first}"
      links[id] = masks.map do |mask|
        cells[mask] = [sites.size, stock.havocs.size - program.havocs.size]
      end
      plan = checker.build_result_plan(program, hypotheses: gamma, translator: trial)
      plans << plan.merge("id" => id)
      run_batch(plans, links) if plans.size >= 6
    end
  end
  run_batch(plans, links)
  files
end

files = measure
files.transpose.each_with_index do |cells, mask|
  syntax, removed, results, typed = cells.transpose
  puts [mask, syntax.sum, removed.sum, results.sum, typed.sum(&:size)].join(" ")
end

# Require exact agreement with the full prediction list on each nonempty
# outcome. Check the proposed minimum mask against every observation.
needs = Hash.new(0)
items = files.filter_map do |cells|
  full = cells.last.last
  raise unless cells.first.last.empty? && cells.all? { |c| c.last.empty? || c.last == full }
  next if full.empty?

  minimum = cells.each_index.reject { |i| cells[i].last.empty? }.reduce(:&)
  raise unless cells.each_index.all? { |i| ((i & minimum) == minimum) == !cells[i].last.empty? }

  needs[minimum] += full.size
  [cells.fetch(minimum).first, full.size]
end
p needs.sort

# Exhaustively cross-check the per-file optimization for this small snapshot.
raise if items.size > 16
costs = {}
(0..items.size).each do |size|
  items.combination(size) do |choice|
    cost = choice.sum(&:first)
    gain = choice.sum(&:last)
    costs[gain] = [costs.fetch(gain, cost), cost].min
  end
end
p costs.sort
