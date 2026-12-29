# frozen_string_literal: true

require_relative "source"
require_relative "demand"
require_relative "../input"

root, project, output = ARGV
scanner = Chain::Source.new.initialize_mode([:branch, :short_circuit])
scanner.scan(Prism.parse(Input.read(root)).value)
graph = scanner.build
owners = scanner.defs.keys.map(&:first).uniq
puzzle = Chain::Puzzle.new(graph, extra: owners)
modules = JSON.parse(File.read(File.join(project, ".sigfactory/cache/lookup-5.json"))).fetch("modules")
trial = Chain::Demand.new(puzzle, scanner.demands, modules)
components = trial.components
p puzzle.summary
p components: components.size, demands: scanner.demands.size, summary: trial.measure(components)
File.open(output, File::WRONLY | File::CREAT | File::EXCL, 0600) do |f|
  f.puts JSON.generate(alphabet: puzzle.universe, components: components)
end
