# frozen_string_literal: true

require_relative "guard_table"

module Chain
  class JoinGuards < GuardTable
    def cut
      propagate
      unknown = values.select { |_,types| types.empty? }.keys.to_set
      values.each_key do |id|
        next if unknown.include?(id)
        absent = sources[id] & unknown
        leaks[id] += absent.size
        sources[id].subtract(absent)
      end
      solve(max_classes:Float::INFINITY)
    end

    def self.report(data,projects)
      base,followers = PaidLimits.measure(data,nil)
      added = Set.new
      safer = Set.new
      counts = Hash.new(0)
      data.each_with_index do |row,i|
        old = GuardTable.new(row).solve(max_classes:Float::INFINITY)
        table = new(row).cut
        fresh = (table.values.keys - old.values.keys).to_set
        checks = table.guards.to_set & fresh
        support = table.support
        nil_risk = support.select { |id,_| table.values[id] == Set["nil"] }.values.reduce(Set.new,:|)
        fresh.each { |id| added << [i,id] }
        (fresh - nil_risk).each { |id| safer << [i,id] }
        counts[:join_checks] += checks.size
        counts[:checks_excluding_nil_only_dependencies] += (checks - nil_risk).size
        counts[:all_checks] += table.guards.size
        counts[:new_inputs] += fresh.sum { |id| table.leaks[id] }
        counts[:total_inputs] += table.guards.sum { |id| table.leaks[id] }
        counts[:supported] += support.values.reduce(Set.new,:|).size
        checks.each { |id| counts[support.fetch(id).size] += 1 }
      end
      ids = data.flat_map.with_index { |row,i| row[1].grep_v(/^m:.*#initialize$/).map { |id| [i,id] } }.to_set
      masks = CohortCurve.masks(ids,projects)
      p counts
      [added,safer].each { |set| p candidates: set.size, outside: CohortCurve.counts(set-base-followers,masks) }
    end
  end
end
if $PROGRAM_NAME == __FILE__
  pairs = ARGV.each_slice(2).to_a
  runs = pairs.map { Chain::MemoSources.gather(*_1, extend_contracts: true) }
  data = Chain::MemoSources.connect(Chain::PaidLimits.prepare(runs),runs)
  Chain::JoinGuards.report(data,pairs.map(&:last))
end
