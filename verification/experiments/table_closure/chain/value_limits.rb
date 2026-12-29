# frozen_string_literal: true

require_relative "captured_formal"

module Chain
  class ValueLimits < CapturedFormal
    def bound_graph
      copy = super
      @shapes = {}.compare_by_identity
      @events.each do |id, events|
        next if events.empty? || events.any? { !_1[2] }
        copy.rows.fetch(id).zip(events).each do |edge, event|
          @shapes[edge] = event[1] if edge.stop == :unknown_value
        end
      end
      copy
    end

    def classify(raw)
      raw.rows.filter_map do |id, edges|
        stops = edges.select(&:stop)
        next unless stops.map(&:stop).uniq == [:unknown_value]
        types = stops.map { @shapes.fetch(_1) }.uniq
        [id, types.one? ? types.first : :mixed]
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
  runs = pairs.map { Chain::ValueLimits.gather(*_1) }
  p runs.flat_map { _1[1].values }.tally
  data = Chain::PaidLimits.prepare(runs).zip(runs).map { |row,run| [*row.take(5),run[1]] }
  rows = Chain::PaidLimits.trials(data)
  active = data.map do |row|
    [*row.take(5), row.last.select { |_,v| v == :call_node }.transform_values { :compatible }]
  end
  gated = Chain::ViewLimits.paid(active, per_definition: true, stop: :unknown_value)
  rows[:checked] = Chain::PaidLimits.measure(gated,nil)
  Chain::PaidLimits.report(data, rows, pairs.map(&:last))
end
