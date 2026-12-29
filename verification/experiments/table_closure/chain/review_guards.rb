# frozen_string_literal: true

require_relative "gap_partition"
require_relative "result_guards"

module Chain
  module ReviewGuards
    def self.kind(id,table,eligible)
      types = table.values[id]
      return :no_anchor unless types
      return :nil_only if types == Set["nil"]
      return :single_exit if eligible.include?(id)
      return :other_guard if table.leaks[id].positive?
      :transfer
    end

    def self.report(data,pairs)
      counts = Hash.new(0)
      PaidLimits.measure(data,nil) do |chosen|
        data.each_with_index do |row,i|
          paid = chosen.filter_map { |app,id| id if app == i }.to_set
          table = GuardTable.new(row).solve
          eligible = ResultGuards.new.eligible(pairs[i].first,table)
          GapPartition.partition(row,paid).fetch([:review]).each do |id|
            direct = row.first.rows.fetch(id).any? { |e| row[3].include?(e.source) && !paid.include?(e.source) }
            counts[[direct,id[0],kind(id,table,eligible)]] += 1
          end
        end
      end
      p counts
    end
  end
end

if $PROGRAM_NAME == __FILE__
  pairs = ARGV.each_slice(2).to_a
  runs = pairs.map { Chain::MemoSources.gather(*_1,extend_contracts: true) }
  Chain::ReviewGuards.report(Chain::MemoSources.connect(Chain::PaidLimits.prepare(runs),runs),pairs)
end
