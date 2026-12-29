# frozen_string_literal: true

require_relative "rest_dispatch"
require_relative "receiver_limits"

module Chain
  class ReviewOverlap
    def self.matches(pair,run,row,scan)
      reader = RestDispatch.new(*pair)
      shared = SharedReaders.new(pair.last,scan)
      graph,ids,_,fees = row
      result = {}
      ids.grep_v(/^m:.*#initialize$/).each do |id|
        gates = graph.rows.fetch(id,[]).map(&:source).compact & fees.to_a
        next if gates.empty?
        run[5].fetch(id,[]).each_with_index do |request,index|
          key = PathPrice.keys(id,index,request,false).first
          raise "Absent review" unless gates.include?(key)
          call = scan.call_sites(request)&.first
          next unless reader.inspect_call(shared.flow(request),call) == :matched
          result[key] = reader.inspect_call(scan.flow(request),call) == :matched ? :strict : ReceiverLimits.family(request.first)
        end
      end
      result
    end
  end
end

if $PROGRAM_NAME == __FILE__
  pairs = ARGV.each_slice(2).to_a
  runs,scans = pairs.map { Chain::CallShapes.collect_flow(*_1) }.transpose
  data = Chain::MemoSources.connect(Chain::PaidLimits.prepare(runs),runs)
  matches = pairs.map.with_index { |pair,i| Chain::ReviewOverlap.matches(pair,runs[i],data[i],scans[i]) }
  p matches.flat_map(&:values).tally
  base,followers,costs = Chain::PaidLimits.measure(data,nil) do |chosen|
    p chosen.filter_map { |i,key| matches[i].fetch(key,:other) if data[i][3].include?(key) }.tally
  end
  p [base.size,followers.size,costs]
end
