# frozen_string_literal: true

require_relative "memo_sources"

module Chain
  class EvidenceFloor
    # Count only obligations at the target itself. A changed target
    # gets full credit unconditionally, even if it needs several fixes.
    def self.counts(data)
      cells = Hash.new(0)
      buckets = Hash.new(0)
      data.each_with_index do |(g,ids,extra,fees,missing,_),i|
        ids.grep_v(/^m:.*#initialize$/).each do |id|
          edges = g.rows.fetch(id)
          blocked = missing.include?(id) || edges.any?(&:stop)
          sources = edges.filter_map(&:source)
          gate = sources.find { fees.include?(_1) }
          contract = sources.find { extra.include?(_1) }
          cells[[blocked,!!gate,!!contract]] += 1
          next if blocked
          token = gate || contract
          buckets[[i,token]] += 1 if token
        end
      end
      [cells,buckets.values]
    end

    def self.bounds(cells, sizes)
      total = cells.values.sum
      budget = total / 10
      goal = total - budget
      blocked = cells.sum { |(b,_,_),n| b ? n : 0 }
      checked = cells.sum { |(_,g,_),n| g ? n : 0 }
      both = cells.sum { |(b,g,_),n| b && g ? n : 0 }
      free = cells.fetch([false,false,false],0)
      raise "Unclassified target" unless blocked + free + sizes.sum == total
      already = free + sizes.sort.reverse.take(budget).sum
      { total: total, blocked: blocked, checked: checked, overlap: both, free: free,
        input_needed: [blocked-budget,0].max, unchanged_max: already,
        changed_min: [goal-already,0].max }
    end

    def self.report(data)
      %w[m p v].each do |prefix|
        subset = data.map { |g,ids,*rest| [g,ids.grep(/^#{prefix}:/),*rest] }
        parts, groups = counts(subset)
        direct = parts.fetch([false,false,false],0) + groups.sort.reverse.take(data.sum { _1[1].grep_v(/^m:.*#initialize$/).size } / 10).sum
        p kind: prefix, cells: parts, unchanged: direct
      end
      cells, sizes = counts(data)
      p cells: cells, buckets: sizes.tally
      p bounds(cells,sizes)
    end
  end
end

if $PROGRAM_NAME == __FILE__
  runs = ARGV.each_slice(2).map { Chain::MemoSources.gather(*_1, extend_contracts: true) }
  Chain::EvidenceFloor.report(Chain::MemoSources.connect(Chain::PaidLimits.prepare(runs),runs))
end
