# frozen_string_literal: true

require_relative "prepaid"
require_relative "minimum"

module Chain
  class InputCut
    # Charge only original slots. External contracts are prepaid. Inline
    # hidden helper inputs, failing closed on unavailable producers.
    def self.project(graph, ids, extra, demands)
      g = ReceiverCeiling.relax(graph, demands)
      targets = ids.grep_v(/^m:.*#initialize$/).to_set
      copy = Graph.new
      emit = lambda do |id, key, seen|
        edges = g.rows.fetch(key, [])
        if seen.include?(key) || edges.empty?
          copy.add(id, :outside, stop: :unavailable)
          next
        end
        edges.each do |edge|
          source = edge.source
          if !source || targets.include?(source)
            copy.rows.fetch(id) << edge
          elsif extra.include?(source)
            copy.add(id, :prepaid, literal: :available)
          else
            emit.call(id, source, seen | [key])
          end
        end
      end
      targets.each do |id|
        copy.rows[id] = []
        emit.call(id, id, Set.new)
      end
      copy
    end

    def self.audit(run)
      graph, missing, ids, extra, demands = run
      copy = project(graph, ids, extra, demands)
      model = Minimum.new(copy)
      bounds = model.bounds
      keys = copy.rows.keys.to_set
      base = ReceiverCeiling.close(graph, demands, extra) & keys
      realized = ReceiverCeiling.close(graph, demands, extra | bounds[:decisions]) & keys
      raise "Projection mismatch" unless realized == keys && base == model.close([])
      reasons = model.forced.map { |id| copy.rows.fetch(id).filter_map(&:stop).uniq.sort }
      [bounds, reasons, model.forced.map { _1[0] }, (base & missing.to_set).size]
    end

    def self.report(runs)
      rows = runs.map { audit(_1) }
      projected = runs.map do |g, missing, ids, extra, demands|
        Minimum.new(project(g, ids - missing, extra, demands)).bounds
      end
      p prior_population: projected.sum { _1[:total] }, prior_minimum: projected.sum { _1[:lower] },
        prior_witness: projected.sum { _1[:upper] }
      p rows.map { _1.first.slice(:total, :structural_base, :forced, :cyclic_groups, :lower, :upper) }
      p forced: rows.flat_map { _1[2] }.tally, bridges: rows.sum(&:last),
        cycles: rows.flat_map { _1.first[:cycles].map(&:size) }.tally
      p rows.flat_map { _1[1] }.tally.sort_by { |_, count| -count }.first(15)
    end
  end
end

if $PROGRAM_NAME == __FILE__
  Chain::InputCut.report(ARGV.each_slice(2).map { Chain::ReceiverRoots.extract(*_1) })
end
