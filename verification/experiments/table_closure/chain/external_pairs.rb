# frozen_string_literal: true

require_relative "generator_paths"

module Chain
  class ExternalPairs
    def self.groups(row,run)
      graph,_,extra = row
      users = Hash.new { |h,k| h[k] = Set.new }
      graph.rows.each do |id,edges|
        edges.each { |edge| users[edge.source] << id if extra.include?(edge.source) }
      end
      checked = run[5].values.flatten(1).map(&:first).to_set
      extra.to_h do |token|
        size = users[token].size
        kind = if !checked.include?(token)
                 :no_path
               elsif size < 2
                 :single
               elsif size < 7
                 :shared
               else
                 :wide
               end
        [token,kind]
      end
    end

    def self.trials(data,runs,groups)
      counts = groups.flat_map(&:values).tally
      p counts
      rows = {}
      { all: counts.keys }.merge(counts.keys.to_h { |k| [k,[k]] }).each do |kind,kinds|
        plans = runs.zip(groups).map { |run,group| GeneratorPaths.keys(run,group,kinds,first: false) }
        p [kind,plans.sum(&:size),plans.sum { |r| r.values.sum { _1.last.size } }]
        relaxed = RootLimits.relax(data,plans,:generated)
        rows[:"#{kind}_values"] = PaidLimits.measure(OriginLimits.grant(data,groups,kinds),nil)
        next if kind == :no_path
        rows[:"#{kind}_checks"] = PaidLimits.measure(relaxed,nil)
        rows[:"#{kind}_both"] = PaidLimits.measure(OriginLimits.grant(relaxed,groups,kinds),nil)
      end
      rows
    end
  end
end

if $PROGRAM_NAME == __FILE__
  pairs = ARGV.each_slice(2).to_a
  runs = pairs.map { Chain::MemoSources.gather(*_1, extend_contracts: true) }
  data = Chain::MemoSources.connect(Chain::PaidLimits.prepare(runs),runs)
  groups = pairs.map.with_index { |_,i| Chain::ExternalPairs.groups(data[i],runs[i]) }
  Chain::PaidLimits.report(data, Chain::ExternalPairs.trials(data,runs,groups), pairs.map(&:last))
end
