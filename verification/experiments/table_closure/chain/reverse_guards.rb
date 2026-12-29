# frozen_string_literal: true

require_relative "guard_table"

module Chain
  class ReverseGuards < GuardTable
    # Hypothesize a common union per connected component. Never
    # propagate guard obligations backwards or across transformations.
    def propose
      users = Hash.new { |h,k| h[k] = Set.new }
      sources.each { |id,deps| deps.each { |key| users[key] << id } }
      seen = Set.new
      values.each_key do |id|
        next unless seen.add?(id)
        component = [id]
        component.each do |key|
          (users[key] | sources.fetch(key)).each { |other| component << other if seen.add?(other) }
        end
        union = component.reduce(Set.new) { |types,key| types | values.fetch(key) }
        component.each { |key| values[key].merge(union) }
      end
      self
    end

    def self.report(data)
      counts = Hash.new(0)
      PaidLimits.measure(data,nil) do |chosen|
        data.each_with_index do |row,i|
          paid = chosen.filter_map { |app,id| id if app == i }.to_set
          known = Minimum.new(row.first).close(paid)
          [1,Float::INFINITY].each do |limit|
            before = new(row).solve(max_classes:limit)
            after = new(row).propose.solve(max_classes:limit)
            left,right = [before,after].map { |t| t.support.values.reduce(Set.new,:|) - known }
            added = right - left
            counts[[limit,:gain]] += added.size
            counts[[limit,:lost]] += (left - right).size
            counts[[limit,:nil_only]] += added.count { |key| after.values[key] == Set["nil"] }
            counts[[limit,:checks]] += after.support.count { |_,set| set.intersect?(added) }
          end
        end
      end
      p counts
    end
  end
end

if $PROGRAM_NAME == __FILE__
  runs = ARGV.each_slice(2).map { Chain::MemoSources.gather(*_1,extend_contracts: true) }
  Chain::ReverseGuards.report(Chain::MemoSources.connect(Chain::PaidLimits.prepare(runs),runs))
end
