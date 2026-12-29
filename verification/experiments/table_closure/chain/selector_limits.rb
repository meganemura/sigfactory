# frozen_string_literal: true

require_relative "receiver_limits"

module Chain
  class SelectorLimits
    def self.rows(run,row,scan)
      graph,ids,_,fees = row
      ids.grep_v(/^m:.*#initialize$/).filter_map do |id|
        gates = graph.rows.fetch(id,[]).filter_map { |e| e.source if fees.include?(e.source) }
        next if gates.empty?
        requests = run[5].fetch(id,[])
        mapped = requests.each_with_index.flat_map { |r,j| PathPrice.keys(id,j,r,false) }
        steps = requests.flat_map do |r|
          r.last.map.with_index do |name,j|
            family = j.zero? ? ReceiverLimits.family(r.first) : :later
            values = j.zero? ? scan.flow(r) : Set[:unknown]
            [name,CallShapes.arity(scan.call_sites(r)&.at(j)),family,!values.include?(:unknown)]
          end
        end
        steps + [[:unknown,nil,:unmapped,false]] * (gates - mapped).size
      end
    end
  end
end

if $PROGRAM_NAME == __FILE__
  pairs = ARGV.each_slice(2).to_a
  runs,scans = pairs.map { Chain::CallShapes.collect_flow(*_1) }.transpose
  data = Chain::MemoSources.connect(Chain::PaidLimits.prepare(runs),runs)
  rows = runs.each_with_index.flat_map { |run,i| Chain::SelectorLimits.rows(run,data[i],scans[i]) }
  p rows.size, rows.flatten(1).size
  single = rows.select { |row| row.map(&:first).uniq.one? }
  p single.map { |row| row.first.first }.tally.values.sort.reverse.take(10)
  index = single.select { |row| row.first.first == "[]" }
  p index.flatten(1).map { |step| step.drop(1) }.tally
  p index.count { |row| row.all? { |step| step[1] == 1 } }
end
