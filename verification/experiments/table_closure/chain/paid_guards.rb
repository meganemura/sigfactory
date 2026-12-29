# frozen_string_literal: true

require_relative "guard_table"

module Chain
  class PaidGuards < GuardTable
    # Symbols stand for hypothetical checkable types, never observed classes.
    def initialize(row, paid)
      super(row)
      graph,_,extra = row
      contracts = extra & paid
      values.each_key do |id|
        if paid.include?(id)
          values[id] = Set[[:paid,id]]
          sources[id].clear
          leaks[id] = 0
          next
        end
        graph.rows.fetch(id,[]).each do |edge|
          next unless contracts.include?(edge.source)
          next if edge.kind == :gate || edge.message || edge.requires.include?(:free_result)
          next if edge.stop || edge.literal || @targets.include?(edge.source)
          values[id] << [:paid,edge.source]
          leaks[id] -= 1
        end
      end
    end

    def self.report(data)
      counts = Hash.new(0)
      origins = Hash.new(0)
      PaidLimits.measure(data,nil) do |chosen|
        data.each_with_index do |row,i|
          paid = chosen.filter_map { |app,id| id if app == i }.to_set
          known = Minimum.new(row.first).close(paid) | paid
          prior = Set.new
          [Set.new,paid].each_with_index do |seeds,j|
            table = new(row,seeds).solve(max_classes: Float::INFINITY)
            support = table.support
            outside = support.values.reduce(Set.new,:|) - known
            counts[[j,:guards]] += support.size
            counts[[j,:outside]] += outside.size
            counts[[j,:inputs]] += support.keys.sum { |id| table.leaks[id] }
            if j.zero?
              prior = outside
            else
              added = outside - prior
              alternatives = [paid - row[2],paid & row[2]].map do |subset|
                new(row,subset).solve(max_classes: Float::INFINITY).support.values.reduce(Set.new,:|)
              end
              added.each do |id|
                mask = alternatives.map { |set| set.include?(id) }
                types = table.values.fetch(id)
                single = types.size == 1 && types.first.is_a?(Array)
                origins[[mask,single,table.leaks[id].positive?]] += 1
              end
              counts[:added] += (outside - prior).size
              counts[:lost] += (prior - outside).size
              counts[:new_checks] += support.count { |_,set| set.intersect?(outside - prior) }
            end
          end
        end
      end
      p counts,origins
    end
  end
end

if $PROGRAM_NAME == __FILE__
  runs = ARGV.each_slice(2).map { Chain::MemoSources.gather(*_1,extend_contracts: true) }
  Chain::PaidGuards.report(Chain::MemoSources.connect(Chain::PaidLimits.prepare(runs),runs))
end
