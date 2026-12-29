# frozen_string_literal: true

require_relative "guard_table"

module Chain
  module GuardWithdrawal
    def self.partition(table)
      support = table.support
      withdrawn,kept = support.keys.partition { |key| table.values.fetch(key) == Set["nil"] }
      lost = support.values_at(*withdrawn).reduce(Set.new,:|)
      retained = support.values_at(*kept).reduce(Set.new,:|) - lost
      [withdrawn,kept,lost,retained]
    end

    def self.report(data)
      counts = Hash.new(0)
      PaidLimits.measure(data,nil) do |chosen|
        data.each_with_index do |row,i|
          paid = chosen.filter_map { |app,id| id if app == i }.to_set
          known = Minimum.new(row.first).close(paid) | paid
          table = GuardTable.new(row).solve
          withdrawn,kept,lost,retained = partition(table)
          outside = retained - known
          table.support.each do |id,uses|
            next unless uses.intersect?(outside)
            counts[:needed] += 1
            counts[:inputs] += table.leaks[id]
            counts[:placements] += id.start_with?("v:") ? table.leaks[id] : 1
            counts[:upstream] += 1 if known.include?(id)
          end
          counts[:withdrawn] += withdrawn.size
          counts[:remaining_checks] += (kept - lost.to_a).size
          counts[:lost] += lost.size
          counts[:lost_outside] += (lost - known).size
          counts[:retained] += retained.size
          counts[:retained_outside] += (retained - known).size
        end
      end
      p counts
    end
  end
end

if $PROGRAM_NAME == __FILE__
  runs = ARGV.each_slice(2).map { Chain::MemoSources.gather(*_1,extend_contracts: true) }
  Chain::GuardWithdrawal.report(Chain::MemoSources.connect(Chain::PaidLimits.prepare(runs),runs))
end
