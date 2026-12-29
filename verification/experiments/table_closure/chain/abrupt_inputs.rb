# frozen_string_literal: true

require_relative "abrupt_ceiling"
require_relative "expression_flow"

module Chain
  class AbruptInputs < ExpressionFlow
    def edge(target,kind,key,expr,requires = [])
      first = graph.rows.fetch(target,[]).size
      result = super
      @origins ||= {}.compare_by_identity
      graph.rows.fetch(target,[]).drop(first).each { |e| @origins[e] = expr unless @origins.key?(e) }
      result
    end

    def self.candidate?(expr)
      Prism::CallNode === expr && %i[raise fail].include?(expr.name) &&
        !expr.safe_navigation? && !expr.block && (!expr.receiver || expr.receiver.slice == "::Kernel")
    end

    def trial(row)
      graph,ids,_,_,missing = row
      copy = Graph.new
      copy.rows.merge!(graph.rows)
      counts = Hash.new(0)
      defs.each do |key,nodes|
        id = method_id(key)
        next if id.end_with?("#initialize")
        next unless ids.include?(id) && !missing.include?(id) && nodes.one?
        next unless AbruptCeiling.shape(nodes.first) == :ordinary
        edges = graph.rows.fetch(id,[])
        skipped,kept = edges.partition { |e| e.stop == :external_call && AbruptInputs.candidate?(@origins[e]) }
        if skipped.empty?
          counts[:not_blocking] += 1
        elsif kept.none? { |edge| edge.kind != :gate }
          counts[:no_alternative] += 1
        else
          counts[kept.any?(&:stop) ? :other_stop : :candidate] += 1
          copy.rows[id] = kept
        end
      end
      [copy,counts]
    end

    def self.report(data,scans)
      totals = Hash.new(0)
      PaidLimits.measure(data,nil) do |chosen|
        data.each_with_index do |row,i|
          graph,ids,_,_,missing = row
          trial,counts = scans[i].trial(row)
          counts.each { |kind,n| totals[kind] += n }
          paid = chosen.filter_map { |app,key| key if app == i }
          gain = Minimum.new(trial).close(paid) - Minimum.new(graph).close(paid)
          totals[:gain] += (gain & (ids-missing)).size
        end
      end
      p totals
    end
  end
end

if $PROGRAM_NAME == __FILE__
  pairs = ARGV.each_slice(2).to_a
  runs,scans = pairs.map { Chain::AbruptInputs.collect_flow(*_1) }.transpose
  data = Chain::MemoSources.connect(Chain::PaidLimits.prepare(runs),runs)
  Chain::AbruptInputs.report(data,scans)
end
