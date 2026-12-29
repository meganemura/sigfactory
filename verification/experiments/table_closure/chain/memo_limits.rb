# frozen_string_literal: true

require_relative "captured_formal"

module Chain
  class MemoLimits < CapturedFormal
    def build
      @memo = {}.compare_by_identity
      super
    end

    def edge(target, kind, key, expr, requires = [])
      first = graph.rows.fetch(target, []).size
      result = super
      if expr.is_a?(Prism::InstanceVariableOrWriteNode)
        graph.rows.fetch(target).drop(first).each do |e|
          @memo[e] ||= field(key,expr.name) if e.stop == :memoization && !key[1]
        end
      end
      result
    end

    def classify(raw)
      stores = Hash.new { |h,k| h[k] = [] }
      defs.each do |key, nodes|
        next if key[1]
        nodes.each do |node|
          ResponseRoute.nodes(node).each do |n|
            next unless n.class.name.start_with?("Prism::InstanceVariable") && !n.is_a?(Prism::InstanceVariableReadNode)
            stores[field(key,n.name)] << n
          end
        end
      end
      raw.rows.filter_map do |id, edges|
        stops = edges.select(&:stop)
        next if stops.empty? || stops.any? { !%i[complex_store memoization].include?(_1.stop) }
        fields = stops.map { |e| e.stop == :complex_store ? id : @memo[e] }.uniq
        next if fields.include?(nil)
        writes = fields.flat_map { stores.fetch(_1,[]) }
        next unless writes.size == fields.size && writes.all?(Prism::InstanceVariableOrWriteNode)
        [id, fields.zip(writes.map { _1.value.type }).to_h]
      end.to_h
    end

    def self.gather(root, project)
      extract(root, project) do |scan, graph, missing, ids, extra, demands|
        linked = scan.link(graph)
        raw = InputCut.project(linked, ids, extra, demands)
        [raw, scan.classify(raw), linked, ids, extra, demands, missing]
      end
    end

    def self.gate(data,runs,paid)
      data.zip(runs).map do |(g, ids, extra, fees, missing,_),run|
        copy = Graph.new
        copy.rows.merge!(g.rows)
        checks = fees.dup
        run[1].each do |id, fields|
          copy.rows[id] = g.rows.fetch(id).reject { %i[complex_store memoization].include?(_1.stop) }
          copy.add(id,:grant,literal: :available)
          next unless paid
          fields.each do |field, type|
            next unless type == :call_node
            token = "review:memo:" + field
            copy.add(token,:review,stop: :outside) if checks.add?(token)
            copy.add(id,:gate,source: token)
          end
        end
        [copy,ids,extra,checks,missing,{}]
      end
    end
  end
end

if $PROGRAM_NAME == __FILE__
  pairs = ARGV.each_slice(2).to_a
  runs = pairs.map { Chain::MemoLimits.gather(*_1) }
  p targets: runs.sum { _1[1].size }, fields: runs.flat_map { _1[1].values.reduce({},:merge).values }.tally
  data = Chain::PaidLimits.prepare(runs)
  rows = [false,true].to_h { |paid| [paid, Chain::PaidLimits.measure(Chain::MemoLimits.gate(data,runs,paid),nil)] }
  Chain::PaidLimits.report(data, rows, pairs.map(&:last))
end
