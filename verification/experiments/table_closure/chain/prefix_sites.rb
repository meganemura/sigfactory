# frozen_string_literal: true

require_relative "chain_prefixes"
require_relative "call_shapes"

module Chain
  module PrefixSites
    def self.keys(fee,demands,scan)
      id,index,step = JSON.parse(fee.delete_prefix("review:"))
      request = demands.fetch(id).fetch(index)
      sites = scan.call_sites(request)
      return unless sites && sites.size == request.last.size
      prefix = sites.take(step+1)
      [prefix.map(&:slice),prefix.last.object_id]
    end

    def self.inventory(data,runs,scans,chosen)
      sites = Hash.new { |h,k| h[k] = Set.new }
      rows = []
      data.each_with_index do |(graph,ids,_,fees),i|
        ids.grep_v(/^m:.*#initialize$/).each do |id|
          tokens = graph.rows.fetch(id,[]).filter_map { |e| e.source if fees.include?(e.source) }.uniq
          next if tokens.empty?
          rows << tokens.map do |fee|
            matched = keys(fee,runs[i][5],scans[i]) unless fee.start_with?("review:memo:")
            key = [i,matched ? matched.last : fee]
            sites[key] << [i,fee]
            key
          end
        end
      end
      p slots: rows.size, tokens: sites.values.sum(&:size), sites: sites.size,
        unmatched: sites.keys.count { |_,k| String === k },
        repeated: rows.count { |keys| keys.all? { |key| sites[key].size > 1 } },
        paid_duplicates: sites.values.sum { |tokens| [(tokens & chosen.to_set).size - 1,0].max }
    end

    def self.report(data,runs,scans)
      PaidLimits.measure(data,nil) { |chosen| inventory(data,runs,scans,chosen.to_set) }
      groups = Array.new(3) { Hash.new { |h,k| h[k] = Set.new } }
      missing = Set.new
      targets = []
      visit = lambda do |i,origins,kind|
        next unless kind == :chain
        demands = runs[i][5]
        targets << (origins.map(&:first).to_set & data[i][3]).map do |fee|
          keys = self.keys(fee,demands,scans[i])
          missing << [i,fee] unless keys
          prefix = [i,*ChainPrefixes.prefix(fee,demands)]
          [prefix,[prefix,keys ? keys.first : fee],[i,keys ? keys.last : fee]].each_with_index do |key,j|
            groups[j][key] << fee
          end
        end
      end
      PairedEvidence.report(data,runs,visit: visit)
      p missing: missing.size
      groups.each_with_index do |group,j|
        p groups: group.size, widths: group.values.map(&:size).tally,
          all_repeated: targets.count { |keys| keys.all? { |tuple| group.fetch(tuple[j]).size > 1 } }
      end
    end
  end
end

if $PROGRAM_NAME == __FILE__
  runs,scans = ARGV.each_slice(2).map { Chain::CallShapes.collect_flow(*_1) }.transpose
  data = Chain::MemoSources.connect(Chain::PaidLimits.prepare(runs),runs)
  Chain::PrefixSites.report(data,runs,scans)
end
