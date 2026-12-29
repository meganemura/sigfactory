# frozen_string_literal: true

require_relative "contracts"
require_relative "../input"
require_relative "../transitions"

# Restrict comparison to result equations consisting of one direct send.
# An upper bound in a signature need not be the tightest common type.
root, project = ARGV
tree = Prism.parse(Input.read(root)).value
reference = inventory(project)
%i[shape origin].each do |mode|
  scan = Chain::Contracts.new(mode).initialize_mode([:branch, :short_circuit])
  scan.scan(tree)
  graph = scan.build
  groups = scan.contracts.values.filter_map do |entries|
    types = entries.filter_map do |id, target|
      edges = graph.rows.fetch(target)
      next unless target.start_with?("m:") && edges.one? && edges.first.source == id
      status, type = reference[target]
      next unless status == :typed && Chain::Graph.exact?(type)
      type
    end
    types if types.size > 1
  end
  p mode => { comparable: groups.size, slots: groups.sum(&:size),
              differing: groups.count { _1.uniq.size > 1 },
              unanimous_slots: groups.select { _1.uniq.one? }.sum(&:size) }
end
