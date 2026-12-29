# frozen_string_literal: true

require_relative "memo_sources"

module Chain
  module GapPartition
    # Each relaxation removes only its own conjuncts, never a whole row.
    def self.partition(row,paid)
      graph,ids,extra,fees,missing = row
      targets = ids.grep_v(/^m:.*#initialize$/).to_set
      relaxed = Graph.new
      graph.rows.each do |id,edges|
        relaxed.rows[id] = (extra.include?(id) || fees.include?(id)) ? edges : edges.reject(&:stop)
      end
      original = Minimum.new(graph)
      open = targets - missing - original.close(paid)
      groups = { missing: targets & missing, paid: targets & paid }
      by_mask = {}
      [original,Minimum.new(relaxed)].each_with_index do |model,i|
        [Set.new,fees,extra,fees|extra].each_with_index do |grant,j|
          by_mask[i*4+j] = model.close(paid | grant) & open
        end
      end
      groups[:cycle_or_other] = open - by_mask[7]
      by_mask.each do |mask,reached|
        next if mask == 0
        smaller = by_mask.filter_map { |k,v| v if k != mask && (k & mask) == k }
        name = %i[review external stop].each_with_index.filter_map { |label,i| label if mask[i] == 1 }
        groups[name] = reached - smaller.reduce(Set.new,:|)
      end
      raise "overlap" unless groups.values.sum(&:size) == groups.values.reduce(Set.new,:|).size
      groups
    end

    def self.report(data,projects)
      rows = Hash.new { |h,k| h[k] = [Set.new,Set.new,{}] }
      rows[:baseline] = PaidLimits.measure(data,nil) do |chosen|
        data.each_with_index do |row,i|
          paid = chosen.filter_map { |app,id| id if app == i }.to_set
          partition(row,paid).each do |kind,keys|
            keys.each { |key| rows[kind][1] << [i,key] }
          end
        end
      end
      PaidLimits.report(data,rows,projects)
    end
  end
end

if $PROGRAM_NAME == __FILE__
  pairs = ARGV.each_slice(2).to_a
  runs = pairs.map { Chain::MemoSources.gather(*_1,extend_contracts: true) }
  Chain::GapPartition.report(Chain::MemoSources.connect(Chain::PaidLimits.prepare(runs),runs),pairs.map(&:last))
end
