# frozen_string_literal: true

require_relative "callback_results"
require_relative "stop_ancestry"

module Chain
  class ComplexAncestry < CallbackResults
    def self.receiver(call)
      case call.receiver
      when nil,Prism::SelfNode then :self
      when Prism::CallNode then :call_result
      when Prism::ConstantReadNode,Prism::ConstantPathNode then :constant
      when Prism::LocalVariableReadNode then :local
      when Prism::InstanceVariableReadNode then :field
      else :expression
      end
    end

    def family(edges,detail: false)
      calls = edges.select { |e| e.stop == :complex_call }.map { |e| @calls[e] }
      kinds = calls.map { |call| detail ? ComplexAncestry.receiver(call) : CallbackResults.family(call) }.uniq
      kinds.one? ? kinds.first : :mixed
    end

    def self.report(data,scans)
      counts = Hash.new(0)
      detail = Hash.new(0)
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
            next unless kinds == [:other]
            forms = origins.map { |root,_| scans[i].family(graph.rows.fetch(root),detail: true) }.uniq
            detail[forms.one? ? forms.first : :mixed] += 1
          end
        end
      end
      p counts,detail
    end
  end
end

if $PROGRAM_NAME == __FILE__
  runs,scans = ARGV.each_slice(2).map { Chain::ComplexAncestry.collect_flow(*_1) }.transpose
  data = Chain::MemoSources.connect(Chain::PaidLimits.prepare(runs),runs)
  Chain::ComplexAncestry.report(data,scans)
end
