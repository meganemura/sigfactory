# frozen_string_literal: true

require_relative "memo_sources"
require_relative "cohort_curve"

module Chain
  class PremiseLoss
    def self.losses(graph, paid)
      model = Minimum.new(graph)
      known = model.close(paid)
      groups = Hash.new { |h,k| h[k] = Set.new }
      (known - paid).each do |id|
        graph.rows.fetch(id).each { |edge| edge.requires.each { |tag| groups[tag] << id } }
      end
      groups[:base_init_only] = groups.fetch(:after_initialization, Set.new) & model.close([])
      groups.transform_values do |blocked|
        reduced = Minimum.new(graph)
        reduced.forced.merge(blocked)
        known - reduced.close(paid)
      end
    end

    def self.report(data, projects)
      chosen = nil
      base, following, = PaidLimits.measure(data,nil) { |keys| chosen = keys }
      score = base | following
      cuts = Hash.new { |h,k| h[k] = Set.new }
      data.each_with_index do |(graph,*),i|
        paid = chosen.filter_map { |j,key| key if i == j }.to_set
        losses(graph,paid).each { |tag,ids| cuts[tag].merge(ids.map { |key| [i,key] }) }
      end
      masks = CohortCurve.masks(score,projects)
      p CohortCurve.counts(score,masks)
      cuts.each { |tag,ids| p [tag,(ids & base).size,*CohortCurve.counts(ids,masks)] }
    end
  end
end

if $PROGRAM_NAME == __FILE__
  pairs = ARGV.each_slice(2).to_a
  runs = pairs.map { Chain::MemoSources.gather(*_1,extend_contracts: true) }
  Chain::PremiseLoss.report(Chain::MemoSources.connect(Chain::PaidLimits.prepare(runs),runs),pairs.map(&:last))
end
