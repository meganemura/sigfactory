# frozen_string_literal: true

require_relative "guard_table"
require_relative "gap_partition"

module Chain
  class JointChecks
    def self.report(data,projects)
      groups = Hash.new { |h,k| h[k] = Set.new }
      details = Hash.new(0)
      chosen = nil
      PaidLimits.measure(data,nil) { |keys| chosen = keys }
      data.each_with_index do |row,i|
        paid = chosen.filter_map { |j,key| key if i == j }.to_set
        joint = GapPartition.partition(row,paid).fetch([:review,:external])
        table = GuardTable.new(row).solve
        table.support.each do |guard,targets|
          hits = targets & joint
          next if hits.empty?
          details[[table.values.fetch(guard) == Set["nil"],table.leaks[guard],hits.size,hits.include?(guard)]] += 1
          groups[:guards] << [i,guard]
          hits.each { |key| groups[:supported] << [i,key] }
        end
        raw = GuardTable.new(row).propagate
        joint.each do |id|
          values = raw.values.fetch(id)
          category = if values.empty? then :empty
                     elsif !table.values.key?(id) then :pruned
                     elsif values == Set["nil"] then :nil_only
                     else :anchored end
          yield i,id,category if block_given?
          groups[category] << [i,id]
          groups[:all] << [i,id]
        end
      end
      p details
      masks = CohortCurve.masks(groups[:all],projects)
      groups.each { |key,ids| p [key,ids.size,CohortCurve.counts(ids,masks)] }
    end
  end
end

if $PROGRAM_NAME == __FILE__
  pairs = ARGV.each_slice(2).to_a
  runs = pairs.map { Chain::MemoSources.gather(*_1,extend_contracts: true) }
  Chain::JointChecks.report(Chain::MemoSources.connect(Chain::PaidLimits.prepare(runs),runs),pairs.map(&:last))
end
