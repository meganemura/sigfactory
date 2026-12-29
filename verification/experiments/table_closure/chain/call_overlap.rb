# frozen_string_literal: true

require_relative "shared_calls"

module Chain
  class CallOverlap
    def self.reuse(groups,paid)
      duplicates = 0
      additional = Set.new
      groups.each do |group|
        next unless group.size > 1 && group.map { |r| r.drop(2) }.uniq.one?
        keys = group.map { |r| r[1] }.to_set
        hits = (keys & paid).size
        next if hits.zero?
        duplicates += hits - 1
        additional.merge(keys - paid)
      end
      [duplicates,additional]
    end

    def self.report(data,runs,scans)
      counts = Hash.new(0)
      PaidLimits.measure(data,nil) do |chosen|
        data.each_with_index do |row,i|
          graph,ids,_,_,missing = row
          paid = chosen.filter_map { |app,key| key if app == i }.to_set
          groups = SharedCalls.groups(runs[i],row,scans[i])
          duplicates,additional = reuse(groups,paid)
          model = Minimum.new(graph)
          known = model.close(paid)
          targets = (ids - missing).to_set
          counts[:duplicates] += duplicates
          counts[:additional] += additional.size
          counts[:gain] += ((model.close(paid | additional) - known) & targets).size
          all = groups.select { |g| g.size > 1 }.flatten(1).map { |r| r[1] }
          counts[:free_repeated] += ((model.close(paid | all) - known) & targets).size
        end
      end
      p counts
    end
  end
end
if $PROGRAM_NAME == __FILE__
  pairs = ARGV.each_slice(2).to_a
  runs,scans = pairs.map { Chain::CallShapes.collect_flow(*_1) }.transpose
  data = Chain::MemoSources.connect(Chain::PaidLimits.prepare(runs),runs)
  Chain::CallOverlap.report(data,runs,scans)
end
