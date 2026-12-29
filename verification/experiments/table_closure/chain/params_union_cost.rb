# frozen_string_literal: true

require_relative "receiver_limits"

module Chain
  class ParamsUnionCost
    def self.report(data,runs)
      counts = Hash.new(0)
      lengths = []
      PaidLimits.measure(data,nil) do |chosen|
        data.each_with_index do |(graph,ids,extra,fees,missing),i|
          paid = chosen.filter_map { |app,key| key if app == i }.to_set
          model = Minimum.new(graph)
          targets = (ids - missing).to_set - paid
          known = model.close(paid)
          grants = Set.new
          ids.grep_v(/^m:.*#initialize$/).each do |id|
            gates = graph.rows.fetch(id,[]).filter_map { |e| e.source if fees.include?(e.source) }.to_set
            first = Set.new
            second = Set.new
            runs[i][5].fetch(id,[]).each_with_index do |r,index|
              next unless ReceiverLimits.family(r.first) == :params
              lengths << r.last.size
              keys = PathPrice.keys(id,index,r,false)
              first << keys.first
              second << keys[1] if keys[1]
              grants << r.first if extra.include?(r.first)
            end
            next if first.empty?
            grants.merge(first).merge(second)
            next unless first | second == gates
            counts[:complete] += 1
            counts[:two] += 1 unless second.empty?
            counts[:first] += first.size
            counts[:second] += second.size
          end
          counts[:extra_reviews] += ((grants & fees) - paid).size
          counts[:extra_contracts] += ((grants & extra) - paid).size
          counts[:gain] += ((model.close(paid | grants) - known) & targets).size
        end
      end
      p lengths.tally,counts
    end
  end
end
if $PROGRAM_NAME == __FILE__
  pairs = ARGV.each_slice(2).to_a
  runs = pairs.map { Chain::MemoSources.gather(*_1, extend_contracts: true) }
  data = Chain::MemoSources.connect(Chain::PaidLimits.prepare(runs),runs)
  Chain::ParamsUnionCost.report(data,runs)
end
