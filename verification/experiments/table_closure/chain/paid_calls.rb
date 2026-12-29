# frozen_string_literal: true

require_relative "paid_formal"

module Chain
  class PaidCalls < PaidFormal
    def build
      @classes = {}.compare_by_identity
      super
    end

    def edge(target, kind, key, expr, requires = [])
      first = graph.rows.fetch(target, []).size
      result = super
      if expr.is_a?(Prism::CallNode)
        graph.rows.fetch(target).drop(first).each do |edge|
          @classes[edge] ||= CallLinks.shape(expr, :complex_call) if edge.stop == :complex_call
        end
      end
      result
    end

    def classify(raw)
      Minimum.new(raw).forced.filter_map do |id|
        edges = raw.rows.fetch(id).select(&:stop)
        next unless edges.all? { _1.stop == :complex_call }
        kinds = edges.map { @classes.fetch(_1, :unclassified) }.uniq
        [id, kinds.one? ? kinds.first : :mixed]
      end.to_h
    end

    def self.gather(root, project)
      extract(root, project) do |scan, graph, missing, ids, extra, demands|
        linked = scan.link(graph)
        raw = InputCut.project(linked, ids, extra, demands)
        [raw, scan.classify(raw), linked, ids, extra, demands, missing]
      end
    end

    def self.data(pairs)
      runs = pairs.map { gather(*_1) }
      PaidLimits.prepare(runs).zip(runs).map do |row,run|
        raise "Mismatch" unless row.last.select { |_,v| v == :complex_call }.keys.to_set == run[1].keys.to_set
        [*row.take(5), run[1]]
      end
    end
  end
end

if $PROGRAM_NAME == __FILE__
  pairs = ARGV.each_slice(2).to_a
  data = Chain::PaidCalls.data(pairs)
  p data.flat_map { _1.last.values }.tally
  Chain::PaidLimits.report(data, Chain::PaidLimits.trials(data), pairs.map(&:last))
end
