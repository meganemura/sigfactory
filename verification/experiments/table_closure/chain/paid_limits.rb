# frozen_string_literal: true

require_relative "paid_curve"
require_relative "cohort_curve"

module Chain
  class PaidLimits
    def self.prepare(runs)
      runs.map do |raw, _, graph, ids, extra, demands, missing|
        priced, fees = PathPrice.priced(graph, ids, extra, demands, false)
        kinds = Minimum.new(raw).forced.to_h do |id|
          stops = raw.rows.fetch(id).filter_map(&:stop).uniq
          [id, stops.one? ? stops.first : :multiple]
        end
        [priced, ids, extra, fees, missing, kinds]
      end
    end

    def self.measure(data, kind, reserved: 0)
      f = Frontier.new
      base = Set.new
      graphs = data.each_with_index.map do |(g,ids,extra,fees,missing,kinds),i|
        copy = Graph.new
        g.rows.each do |id, edges|
          copy.rows[id] = edges
          next unless kind && kinds[id] == kind
          copy.rows[id] = edges.reject(&:stop)
          copy.add(id, :optimistic, literal: :available)
        end
        f.add(i, copy, missing, ids, writers: false, literals: true, additional: extra | fees)
        model = Minimum.new(copy)
        targets = model.inputs.keys & (ids - missing)
        (model.close([]) & targets).each { |id| base << [i,id] }
        [model, targets]
      end
      raise "Baseline mismatch" unless base.size == f.baseline
      solver = Residual.new(f.ways)
      raise ArgumentError unless reserved.between?(0,f.population / 10)
      state = solver.ranges.fetch(f.population / 10 - reserved)
      chosen = solver.selected(state)
      known = Set.new
      graphs.each_with_index do |(model,targets),i|
        keys = chosen.filter_map { |j,id| id if i == j }
        ((model.close(keys) - keys) & targets).each { |id| known << [i,id] }
      end
      raise "Replay mismatch" unless base.subset?(known) && known.size == base.size + state.gain
      yield chosen if block_given?
      prices = chosen.map do |i,id|
        _, _, extra, fees = data.fetch(i)
        fees.include?(id) ? :review : extra.include?(id) ? :external : :slot
      end.tally
      [base, known - base, prices]
    end

    def self.report(data, rows, projects)
      ids = data.each_with_index.flat_map { |(_,keys),i| keys.grep_v(/^m:.*#initialize$/).map { |id| [i,id] } }.to_set
      masks = CohortCurve.masks(ids, projects)
      p population: masks.map(&:size)
      rows.sort_by { |_,(a,b,_)| -(a.size+b.size) }.each do |kind,(a,b,prices)|
        counts = [a,b,a|b].map { CohortCurve.counts(_1, masks) }
        p kind: kind, counts: counts, decisions: prices
      end
    end

    def self.trials(data)
      [nil, *data.flat_map { _1.last.values }.uniq].to_h { |kind| [kind, measure(data, kind)] }
    end
  end
end

if $PROGRAM_NAME == __FILE__
  pairs = ARGV.each_slice(2).to_a
  data = Chain::PaidLimits.prepare(pairs.map { Chain::PathPrice.gather(*_1) })
  Chain::PaidLimits.report(data, Chain::PaidLimits.trials(data), pairs.map(&:last))
end
