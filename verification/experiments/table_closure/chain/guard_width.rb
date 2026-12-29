# frozen_string_literal: true

require_relative "guard_table"

module Chain
  class GuardWidth
    def self.report(data)
      [1,2,3,Float::INFINITY].each do |limit|
        tables = data.map { |row| GuardTable.new(row).solve(max_classes:limit) }
        covered = tables.map { |t| t.support.values.reduce(Set.new,:|) }
        p limit: limit, candidates: tables.sum { |t| t.values.size },
          conditional_without_guards: tables.sum { |t| t.values.size } - covered.sum(&:size),
          checks: tables.sum { |t| t.guards.size }, supported: covered.sum(&:size),
          nil_only: tables.sum { |t| t.guards.count { |id| t.values[id] == Set["nil"] } }
      end
    end
  end
end
if $PROGRAM_NAME == __FILE__
  pairs = ARGV.each_slice(2).to_a
  runs = pairs.map { Chain::MemoSources.gather(*_1, extend_contracts: true) }
  data = Chain::MemoSources.connect(Chain::PaidLimits.prepare(runs),runs)
  Chain::GuardWidth.report(data)
end
