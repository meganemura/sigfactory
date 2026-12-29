# frozen_string_literal: true

require_relative "occurrence_cut"
require_relative "cohort_curve"

module Chain
  class BlockedReach
    # Reverse reachability with no paid overrides. A cycle only contributes
    # if it is downstream of a stop. Count targets once per class.
    def self.groups(graphs)
      groups = Hash.new { |h, k| h[k] = Set.new }
      reverse = Hash.new { |h, k| h[k] = [] }
      graphs.each_with_index do |graph, i|
        model = Minimum.new(graph)
        model.inputs.each do |id, sources|
          sources.each { |s| reverse[[i,s]] << [i,id] }
        end
        model.forced.each do |id|
          kinds = graph.rows.fetch(id).filter_map(&:stop).uniq
          groups[kinds.one? ? kinds.first : :multiple] << [i,id]
          groups[:all] << [i,id]
        end
      end
      groups.transform_values do |roots|
        seen = roots.dup
        queue = roots.to_a
        until queue.empty?
          reverse[queue.pop].each { |key| queue << key if seen.add?(key) }
        end
        [roots, seen - roots]
      end
    end

    def self.report(runs, projects)
      graphs = runs.map { |g,o| OccurrenceCut.relaxation(g, o, nil) }
      rows = groups(graphs)
      ids = graphs.each_with_index.flat_map { |g,i| Minimum.new(g).inputs.keys.map { |id| [i,id] } }.to_set
      masks = CohortCurve.masks(ids, projects)
      rows.each do |kind, sets|
        roots, downstream = sets.map { CohortCurve.counts(_1, masks) }
        p kind: kind, roots: roots, downstream: downstream
      end
    end
  end
end

if $PROGRAM_NAME == __FILE__
  pairs = ARGV.each_slice(2).to_a
  Chain::BlockedReach.report(pairs.map { Chain::OccurrenceCut.collect(*_1) }, pairs.map(&:last))
end
