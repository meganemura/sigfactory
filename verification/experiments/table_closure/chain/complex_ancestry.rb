# frozen_string_literal: true

require_relative "callback_results"
require_relative "stop_ancestry"

module Chain
  class ComplexAncestry < CallbackResults
    def family(edges)
      calls = edges.select { |e| e.stop == :complex_call }.map { |e| @calls[e] }
      kinds = calls.map { |call| CallbackResults.family(call) }.uniq
      kinds.one? ? kinds.first : :mixed
    end

    def self.report(data,scans)
      counts = Hash.new(0)
      PaidLimits.measure(data,nil) do |chosen|
        data.each_with_index do |row,i|
          paid = chosen.filter_map { |app,id| id if i == app }.to_set
          graph = row.first
          model = Minimum.new(graph)
          roots = StopAncestry.roots(graph,model.inputs.keys.to_set - model.close(paid))
          GapPartition.partition(row,paid).fetch([:stop]).each do |id|
            origins = roots.fetch(id)
            next unless origins.map(&:last).uniq == [:complex_call]
            kinds = origins.map { |root,_| scans[i].family(graph.rows.fetch(root)) }.uniq
            counts[kinds.one? ? kinds.first : :mixed] += 1
          end
        end
      end
      p counts
    end
  end
end

if $PROGRAM_NAME == __FILE__
  runs,scans = ARGV.each_slice(2).map { Chain::ComplexAncestry.collect_flow(*_1) }.transpose
  data = Chain::MemoSources.connect(Chain::PaidLimits.prepare(runs),runs)
  Chain::ComplexAncestry.report(data,scans)
end
