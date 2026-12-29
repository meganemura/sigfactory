# frozen_string_literal: true

require_relative "puzzle"
require_relative "source"
require_relative "../input"
require_relative "../transitions"

root, project, output = ARGV
scanner = Chain::Source.new.initialize_mode([:branch, :short_circuit])
scanner.scan(Prism.parse(Input.read(root)).value)
graph = scanner.build
oracle = inventory(project).filter_map do |id, (status, type, _)|
  [id, type] if graph.rows.key?(id) && status == :typed && Chain::Graph.exact?(type)
end.to_h
puzzle = Chain::Puzzle.new(graph, extra: oracle.values)
p puzzle.summary
cuts = oracle.filter_map do |id, type|
  outcome = puzzle.shrink(id, type)
  [id, outcome] if outcome
end.to_h
p tried: cuts.size, reduced: cuts.values.map { _1[:reduced] }.tally,
  single: cuts.values.map { _1[:single] }.tally, eliminated: cuts.values.sum { _1[:eliminated] }
File.open(output, File::WRONLY | File::CREAT | File::EXCL, 0600) do |f|
  f.puts JSON.generate(alphabet: puzzle.universe, lower: puzzle.lower, upper: puzzle.upper,
                      cyclic: puzzle.cyclic.to_a, external: puzzle.open.to_a, cuts: cuts)
end
