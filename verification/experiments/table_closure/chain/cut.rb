# frozen_string_literal: true

require_relative "minimum"
require_relative "source"
require_relative "../input"
require_relative "../transitions"

combined = ARGV.delete("--combined")
require_relative "combination" if combined
root, project, output = ARGV
scan = Chain::Source.new.initialize_mode([:branch, :short_circuit])
scan.scan(Prism.parse(Input.read(root)).value)
graph = combined ? Chain::Combination.trial(scan.defs, Chain::Combination::RULES) : scan.build
problem = Chain::Minimum.new(graph)
bounds = problem.bounds
reference = inventory(project).filter_map do |id, (status, type, _)|
  [id, type] if problem.inputs.key?(id) && status == :typed && Chain::Graph.exact?(type)
end.to_h
decisions = reference.slice(*bounds[:decisions])
answers = graph.close(decisions)
derived = answers.except(*decisions.keys)
checks = derived.filter_map do |id, answer|
  next unless (type = reference[id])
  if type == answer.type
    :agree
  elsif type == "bool" && %w[true false].include?(answer.type)
    :narrower_boolean
  else
    :different
  end
end.tally
reviews = derived.flat_map do |id, answer|
  graph.rows.fetch(id).flat_map(&:requires).uniq.map { |kind| [id, kind] }
end
left = problem.inputs.keys - answers.keys
p bounds.except(:decisions, :cycles)
p decisions: decisions.size, following: derived.values.count { !_1.decisions.empty? },
  independent: derived.values.count { _1.decisions.empty? && _1.requires.empty? },
  conditional: derived.values.count { _1.decisions.empty? && !_1.requires.empty? },
  left: left.size, reviews: reviews.size, compared: checks,
  reasons: left.flat_map { graph.barriers(_1, answers) }.tally
File.open(output, File::WRONLY | File::CREAT | File::EXCL, 0600) do |f|
  f.puts JSON.generate(bounds: bounds, decisions: decisions, derived: derived, reviews: reviews, left: left)
end
