# frozen_string_literal: true

require_relative "origin_limits"
require_relative "root_limits"

module Chain
  class GeneratorPaths
    def self.keys(run, group, kinds, first:)
      run[5].filter_map do |id, requests|
        keys = requests.each_with_index.flat_map do |request,i|
          next [] unless kinds.include?(group[request.first])
          fees = PathPrice.keys(id,i,request,false)
          first ? fees.take(1) : fees
        end
        [id,[:generated,keys]] unless keys.empty?
      end.to_h
    end

    def self.trials(data,runs,groups,first: false)
      sets = OriginLimits::GENERATED.to_h { |k| [k,[k]] }.merge(generated: OriginLimits::GENERATED)
      rows = {}
      sets.each do |kind,kinds|
        by_id = runs.zip(groups).map { |run,group| keys(run,group,kinds,first: first) }
        p kind: kind, targets: by_id.sum(&:size), checks: by_id.sum { |r| r.values.sum { _1.last.size } }
        relaxed = RootLimits.relax(data,by_id,:generated)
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
  groups = Chain::OriginLimits.groups(data,pairs.map(&:last))
  [false,true].each do |first|
    p first: first
    Chain::PaidLimits.report(data, Chain::GeneratorPaths.trials(data,runs,groups,first: first), pairs.map(&:last))
  end
end
