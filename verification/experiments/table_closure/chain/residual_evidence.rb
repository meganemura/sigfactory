# frozen_string_literal: true

require_relative "joint_checks"

module Chain
  class ResidualEvidence
    def self.report(data,projects)
      groups = Hash.new { |h,k| h[k] = Set.new }
      chosen = nil
      base,following, = PaidLimits.measure(data,nil) { |keys| chosen = keys }
      data.each_with_index do |row,i|
        graph,ids,extra,fees,missing = row
        paid = chosen.filter_map { |j,key| key if i == j }.to_set
        model = Minimum.new(graph)
        target = ids.grep_v(/^m:.*#initialize$/).to_set - paid
        known = model.close(paid)
        reviews = model.close(paid | fees)
        contracts = model.close(paid | fees | extra)
        independent = model.close([])
        raw = GuardTable.new(row).propagate
        table = GuardTable.new(row).solve
        (target - known).each do |id|
          stage = if missing.include?(id) then :missing
                  elsif reviews.include?(id) then :reviews
                  elsif contracts.include?(id) then :contracts
                  else :blocked end
          types = table.values[id]
          evidence = if types then types == Set["nil"] ? :nil_only : :candidate
                     elsif raw.values[id]&.any? then :pruned
                     else :empty end
          groups[[stage,evidence]] << [i,id]
          yield i,id,raw,known,independent if block_given? && evidence == :empty && %i[blocked missing].include?(stage)
        end
      end
      masks = CohortCurve.masks(groups.values.reduce(Set.new,:|),projects)
      groups.each { |key,ids| p [key,CohortCurve.counts(ids,masks)] }
      p [base.size,following.size,masks.map(&:size)]
    end
  end
end

if $PROGRAM_NAME == __FILE__
  pairs = ARGV.each_slice(2).to_a
  runs = pairs.map { Chain::MemoSources.gather(*_1,extend_contracts: true) }
  Chain::ResidualEvidence.report(Chain::MemoSources.connect(Chain::PaidLimits.prepare(runs),runs),pairs.map(&:last))
end
