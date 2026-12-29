# frozen_string_literal: true

require_relative "external_tails"

module Chain
  class PaidExternalRoots
    def self.report(data,pairs)
      readers = pairs.map { |pair| ExternalTails.new(*pair) }
      groups = data.map.with_index { |row,i| readers[i].groups(row) }
      selected = nil
      base,followers = PaidLimits.measure(data,nil) { |chosen| selected = chosen }
      known = base | followers
      counts = Hash.new(0)
      widths = []
      groups.each_with_index do |group,i|
        row = data[i]
        paid = selected.filter_map { |j,key| key if i == j && row[2].include?(key) }.to_set
        covered = group.select { |id,_| known.include?([i,id]) }
        uses = covered.values.flat_map(&:last).tally
        raise "Missing external decision" unless uses.keys.to_set.subset?(paid)
        counts[:paid_elsewhere] += (paid - uses.keys).size
        widths.concat(uses.values)
        counts[:targets] += covered.size
        counts[:multi] += covered.count { |_,(_,keys)| keys.size > 1 }
        uses.each do |key,n|
          shape = readers[i].classify(key)
          counts[[shape,:keys]] += 1
          counts[[shape,:uses]] += n
        end
      end
      p counts, widths.tally
    end
  end
end
if $PROGRAM_NAME == __FILE__
  pairs = ARGV.each_slice(2).to_a
  runs = pairs.map { Chain::MemoSources.gather(*_1, extend_contracts: true) }
  data = Chain::MemoSources.connect(Chain::PaidLimits.prepare(runs),runs)
  Chain::PaidExternalRoots.report(data,pairs)
end
