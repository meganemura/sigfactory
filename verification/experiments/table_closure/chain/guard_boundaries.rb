# frozen_string_literal: true

require_relative "guard_table"

module Chain
  module GuardBoundaries
    def self.report(data)
      counts = Hash.new(0)
      data.each do |row|
        table = GuardTable.new(row).solve
        table.guards.each do |key|
          n = table.leaks.fetch(key)
          boundary = { "m" => :normal_exit, "p" => :entry, "v" => :separate_writes }.fetch(key[0])
          group = [boundary,table.values[key] == Set["nil"]]
          counts[[group,:slots]] += 1
          counts[[group,:inputs]] += n
          counts[[group,:multiple]] += 1 if n > 1
          counts[[group,:checks]] += boundary == :separate_writes ? n : 1
        end
      end
      p counts
    end
  end
end

if $PROGRAM_NAME == __FILE__
  runs = ARGV.each_slice(2).map { Chain::MemoSources.gather(*_1,extend_contracts: true) }
  Chain::GuardBoundaries.report(Chain::MemoSources.connect(Chain::PaidLimits.prepare(runs),runs))
end
