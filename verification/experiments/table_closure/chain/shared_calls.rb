# frozen_string_literal: true

require_relative "call_shapes"

module Chain
  class SharedCalls
    def self.groups(run,row,scan)
      graph,ids,_,fees = row
      groups = Hash.new { |h,k| h[k] = [] }.compare_by_identity
      ids.grep_v(/^m:.*#initialize$/).each do |id|
        gates = graph.rows.fetch(id,[]).filter_map { |e| e.source if fees.include?(e.source) }.to_set
        next if gates.empty?
        run[5].fetch(id,[]).each_with_index do |request,index|
          sites = scan.call_sites(request)
          PathPrice.keys(id,index,request,false).each_with_index do |fee,j|
            raise "Missing gate" unless gates.include?(fee)
            next unless sites && sites[j]
            groups[sites[j]] << [id,fee,request.first,request.last.take(j+1)]
          end
        end
      end
      groups.values
    end

    def self.report(groups)
      shared = groups.select { |g| g.size > 1 }
      p checks: groups.sum(&:size), calls: groups.size, multiplicity: groups.map(&:size).tally,
        targets: shared.flatten(1).map(&:first).uniq.size,
        agreeing: shared.count { |g| g.map { |r| r.drop(2) }.uniq.one? }
    end
  end
end

if $PROGRAM_NAME == __FILE__
  pairs = ARGV.each_slice(2).to_a
  runs,scans = pairs.map { Chain::CallShapes.collect_flow(*_1) }.transpose
  data = Chain::MemoSources.connect(Chain::PaidLimits.prepare(runs),runs)
  groups = runs.flat_map.with_index do |run,i|
    Chain::SharedCalls.groups(run,data[i],scans[i]).map { |g| g.map { |id,*rest| [[i,id],*rest] } }
  end
  Chain::SharedCalls.report(groups)
end
