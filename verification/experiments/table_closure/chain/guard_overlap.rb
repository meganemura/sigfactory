# frozen_string_literal: true

require_relative "guard_table"

module Chain
  class GuardOverlap
    def self.report(data,projects)
      base,followers = PaidLimits.measure(data,nil,reserved:4)
      derived = base | followers
      full = Set.new
      limited = Set.new
      counts = Hash.new(0)
      sizes = []
      data.each_with_index do |row,i|
        table = GuardTable.new(row).solve
        support = table.support
        nil_only = support.keys.select { |key| table.values[key] == Set["nil"] }
        excluded = support.values_at(*nil_only).reduce(Set.new,:|)
        counts[:nil_only] += nil_only.size
        support.each do |id,users|
          users.each { |key| full << [i,key] }
          next if excluded.include?(id)
          counts[:guards] += 1
          counts[:inputs] += table.leaks[id]
          remaining = users - excluded
          sizes << remaining.size
          remaining.each { |key| limited << [i,key] }
        end
      end
      ids = data.flat_map.with_index { |row,i| row[1].grep_v(/^m:.*#initialize$/).map { |id| [i,id] } }.to_set
      masks = CohortCurve.masks(ids,projects)
      p counts, sizes.tally
      [full,limited].each do |set|
        p supported: CohortCurve.counts(set,masks), outside: CohortCurve.counts(set-derived,masks)
      end
    end
  end
end
if $PROGRAM_NAME == __FILE__
  pairs = ARGV.each_slice(2).to_a
  runs = pairs.map { Chain::MemoSources.gather(*_1, extend_contracts: true) }
  data = Chain::MemoSources.connect(Chain::PaidLimits.prepare(runs),runs)
  Chain::GuardOverlap.report(data,pairs.map(&:last))
end
