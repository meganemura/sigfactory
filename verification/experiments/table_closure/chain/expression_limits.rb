# frozen_string_literal: true

require_relative "captured_formal"

module Chain
  class ExpressionLimits < CapturedFormal
    def build
      @forms_by_edge = {}.compare_by_identity
      super
    end

    def edge(target, kind, key, expr, requires = [])
      first = graph.rows.fetch(target, []).size
      result = super
      graph.rows.fetch(target).drop(first).each do |edge|
        @forms_by_edge[edge] ||= expr.type if %i[expression container].include?(edge.stop)
      end
      result
    end

    def classify(raw)
      raw.rows.filter_map do |id, edges|
        stops = edges.select(&:stop)
        kinds = stops.map(&:stop).uniq
        next if kinds.empty?
        if kinds.size > 1
          next [id, kinds.intersect?(%i[complex_call external_call receiver unknown_value]) ? :mixed_send : :mixed_rest]
        end
        next unless %i[expression container].include?(kinds.first)
        types = stops.map { @forms_by_edge.fetch(_1, :unmapped) }.uniq
        [id, types.one? ? types.first : :mixed_form]
      end.to_h
    end

    def self.gather(root, project)
      extract(root, project) do |scan, graph, missing, ids, extra, demands|
        linked = scan.link(graph)
        raw = InputCut.project(linked, ids, extra, demands)
        [raw, scan.classify(raw), linked, ids, extra, demands, missing]
      end
    end
  end
end

if $PROGRAM_NAME == __FILE__
  pairs = ARGV.each_slice(2).to_a
  runs = pairs.map { Chain::ExpressionLimits.gather(*_1) }
  p runs.flat_map { _1[1].values }.tally
  data = Chain::PaidLimits.prepare(runs).zip(runs).map { |row,run| [*row.take(5),run[1]] }
  Chain::PaidLimits.report(data, Chain::PaidLimits.trials(data), pairs.map(&:last))
end
