# frozen_string_literal: true

require_relative "captured_formal"

module Chain
  class YieldLimits < CapturedFormal
    def site(edge)
      read, key = @origins[edge]
      return unless read && defs.fetch(key).one?
      parts = ResponseRoute.nodes(defs.fetch(key).first)
      parents = {}
      parts.each { |n| n.compact_child_nodes.each { |child| parents[child] = n } }
      scope = read
      remaining = read.depth
      while (scope = parents[scope])
        return if scope.is_a?(Prism::DefNode)
        next unless scope.is_a?(Prism::BlockNode) || scope.is_a?(Prism::LambdaNode)
        if remaining.positive?
          remaining -= 1
          next
        end
        params = scope.parameters
        return unless params.is_a?(Prism::BlockParametersNode) && params.parameters
        return unless params.parameters.requireds.any? { |p| p.respond_to?(:name) && p.name == read.name }
        call = parents[scope]
        return call if call.is_a?(Prism::CallNode) && call.block == scope
        return
      end
      nil
    end

    def self.gather(root, project)
      extract(root, project) do |scan, graph, missing, ids, extra, demands|
        linked = scan.link(graph)
        raw = InputCut.project(linked, ids, extra, demands)
        sites = {}.compare_by_identity
        groups = {}
        raw.rows.each do |id, edges|
          stops = edges.select(&:stop)
          next unless stops.map(&:stop).uniq == [:local_binding]
          calls = stops.map { scan.site(_1) }
          next if calls.include?(nil)
          groups[id] = calls.map { |c| sites[c] ||= "review:yield:#{sites.size}" }.uniq
        end
        [raw, groups, linked, ids, extra, demands, missing]
      end
    end

    def self.gate(data, runs, paid)
      data.zip(runs).map do |(g,ids,extra,fees,missing,_),run|
        copy = Graph.new
        copy.rows.merge!(g.rows)
        checks = fees.dup
        run[1].each do |id, keys|
          copy.rows[id] = g.rows.fetch(id).reject { _1.stop == :local_binding }
          copy.add(id, :grant, literal: :available)
          next unless paid
          keys.each do |key|
            copy.add(key, :review, stop: :outside) if checks.add?(key)
            copy.add(id, :gate, source: key)
          end
        end
        [copy, ids, extra, checks, missing, {}]
      end
    end
  end
end

if $PROGRAM_NAME == __FILE__
  pairs = ARGV.each_slice(2).to_a
  runs = pairs.map { Chain::YieldLimits.gather(*_1) }
  p targets: runs.sum { _1[1].size }, calls: runs.sum { _1[1].values.flatten.uniq.size }
  data = Chain::PaidLimits.prepare(runs)
  rows = [false,true].to_h { |paid| [paid, Chain::PaidLimits.measure(Chain::YieldLimits.gate(data,runs,paid),nil)] }
  Chain::PaidLimits.report(data, rows, pairs.map(&:last))
end
