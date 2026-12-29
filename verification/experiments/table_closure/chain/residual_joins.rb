# frozen_string_literal: true

require_relative "residual_origins"

module Chain
  class ResidualJoins
    def self.report(data,projects)
      groups = Hash.new { |h,k| h[k] = Set.new }
      patterns = Hash.new(0)
      ResidualOrigins.report(data,projects) do |i,id,edges|
        next if edges.size < 2
        owners = edges.map(&:first).uniq
        reasons = edges.map(&:last).uniq.sort
        groups[[owners.one?,reasons.one?]] << [i,id]
        patterns[reasons] += 1
      end
      masks = CohortCurve.masks(groups.values.reduce(Set.new,:|),projects)
      groups.each { |key,ids| p [key,CohortCurve.counts(ids,masks)] }
      p patterns.sort_by { |_,n| -n }.first(8)
    end
  end
end

if $PROGRAM_NAME == __FILE__
  pairs = ARGV.each_slice(2).to_a
  runs = pairs.map { Chain::MemoSources.gather(*_1,extend_contracts: true) }
  Chain::ResidualJoins.report(Chain::MemoSources.connect(Chain::PaidLimits.prepare(runs),runs),pairs.map(&:last))
end
