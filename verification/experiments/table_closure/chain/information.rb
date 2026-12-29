# frozen_string_literal: true

require_relative "hedging"

module Chain
  class Information
    def initialize(sweep)
      @names = [:nominal, *sweep.scenarios]
      @fs = [sweep.frontier, *sweep.scenarios.map { sweep.frontier([_1]) }]
      @budget = sweep.anchor.size
    end

    # A check isolates one scenario, where reoptimization has zero
    # regret. All other scenarios must use the same set. Any certificate
    # assigning zero weight to the isolated case remains a lower bound.
    def bounds
      h = Hedging.new(@fs, @budget)
      pairs = @names.each_index.to_a.combination(2).map do |a, b|
        w = @names.each_index.map { |i| (i == a || i == b) ? 1 : 0 }
        [h.oracle(w).first, w]
      end
      @names.drop(1).to_h do |name|
        i = @names.index(name)
        [name, pairs.select { |_, w| w[i].zero? }.max_by(&:first)]
      end
    end

    def witness(name, weights)
      i = @names.index(name)
      raise "Invalid check" unless i && i.positive? && weights.fetch(i).zero?
      keep = @names.each_index.reject { _1 == i }
      h = Hedging.new(@fs.values_at(*keep), @budget)
      lower, losses, selected = h.oracle(weights.values_at(*keep))
      losses, selected = h.refine(losses, selected)
      { lower: lower, upper: losses.max, cost: selected.size, nominal: h.ceilings.first - losses.first,
        binding: keep.each_with_index.filter_map { |j, k| @names[j] if losses[k] == losses.max } }
    end
  end
end

if $PROGRAM_NAME == __FILE__
  sweep = Chain::PremiseSweep.new(ARGV.each_slice(2).map { Chain::Supports.load(*_1) })
  info = Chain::Information.new(sweep)
  bounds = info.bounds
  p bounds.transform_values(&:first)
  name, (_, weights) = bounds.min_by { |_, pair| pair.first }
  p check: name, witness: info.witness(name, weights)
end
