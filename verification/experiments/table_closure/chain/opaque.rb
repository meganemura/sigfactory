# frozen_string_literal: true

require_relative "loss"
require_relative "exits"

categories = {}
roles = {}
classification = {}
graphs = Chain::Annotated.load(ARGV) do |index, scan|
  scan.categories.each { |id, kind| categories[[index, id]] = kind }
  scan.roles.each { |id, map| roles[[index, id]] = map.transform_keys { [index, _1] } }
  exits = Chain::Exits.new.initialize_mode([:branch, :short_circuit] + Chain::Combination::RULES)
  exits.defs.merge!(scan.defs)
  exits.build
  table = exits.exits.close
  exits.classification.each { |id, kind| classification[[index, id]] = [kind, table.key?(id)] }
end
graphs.each do |label, graph|
  trial = Chain::Loss.new(graph)
  seeds, = trial.greedy(393, false)
  trial.trace(seeds, categories, roles) do |groups|
    opaque = groups.select { |_, kinds| kinds == [:opaque] }
    p [label, opaque.keys.map { classification.fetch(_1) }.tally]
  end
end
