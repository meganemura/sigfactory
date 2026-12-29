# frozen_string_literal: true

require_relative "memo_sources"

module Chain
  class MemoBound
    def self.report(data)
      counts = Hash.new(0)
      PaidLimits.measure(data,nil) do |chosen|
        data.each_with_index do |(g,ids,_,_,missing,kinds),i|
          paid = chosen.filter_map { |j,key| key if i == j }.to_set
          targets = (ids - missing).to_set
          model = Minimum.new(g)
          memo = targets.select { |key| kinds[key] == :memoization }.to_set
          counts[:all] += memo.size
          counts[:paid] += (paid & memo).size
          counts[:extra] += ((model.close(paid | memo) - model.close(paid)) & targets).size
          fields = targets.select { |key| key.start_with?("v:") && kinds[key] == :complex_store }.to_set
          old = model.close(paid)
          {fields: fields, both: fields | memo}.each do |label,grant|
            gain = (model.close(paid | grant) - old) & targets
            counts[label] += gain.size
            counts[[label,:downstream]] += (gain - grant).size
          end
        end
      end
      p counts
    end
  end
end
if $PROGRAM_NAME == __FILE__
  pairs = ARGV.each_slice(2).to_a
  runs = pairs.map { Chain::MemoSources.gather(*_1, extend_contracts: true) }
  data = Chain::MemoSources.connect(Chain::PaidLimits.prepare(runs),runs)
  Chain::MemoBound.report(data)
end
