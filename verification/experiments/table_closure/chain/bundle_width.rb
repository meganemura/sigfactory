# frozen_string_literal: true

require_relative "paid_curve"
require_relative "kind_price"

module Chain
  class BundleWidth < Residual
    def initialize(paths, fixed, width)
      @fixed = fixed
      @width = width
      super(paths)
    end

    def price(key) = @fixed.include?(key) ? @width : 1

    # Only strict increases matter under an at-most budget.
    def product(a, b)
      out = Array.new(a.size + b.size - 1, a.first.combine(b.first))
      left, right = [a, b].map do |curve|
        high = -1
        curve.each_index.select do |k|
          next false unless curve[k].gain > high
          high = curve[k].gain
          true
        end
      end
      left.each do |i|
        right.each do |j|
          out[i+j] = a[i].combine(b[j]) if a[i].gain + b[j].gain > out[i+j].gain
        end
      end
      out
    end

    def self.report(runs, shared)
      f = PaidCurve.new(runs, shared)
      keys = f.components.flat_map(&:first)
      budget = f.population / 10
      total = Residual.new(f.ways).ranges.index { _1.gain * 5 >= f.population * 2 }
      %i[slot external].each do |kind|
        fixed = keys.select { f.kind(_1) == kind }.to_set
        min = KindPrice.new(f.ways, fixed).ranges.index { _1.gain * 5 >= f.population * 2 }
        raise "No room for a bundle" unless min < budget
        width = (total - min).ceildiv(budget - min)
        loop do
          solver = new(f.ways, fixed, width)
          states = solver.ranges
          state = states[budget * width] || states.last
          inputs = solver.selected(state)
          raise "Budget" if inputs.sum { solver.price(_1) } > budget * width
          p shared: shared, fixed: kind, width: width, gain: state.gain, counts: f.check(inputs, state.gain)
          break if state.gain * 5 >= f.population * 2
          width += 1
          raise "No feasible width" if width > keys.size
        end
      end
    end
  end
end

if $PROGRAM_NAME == __FILE__
  runs = ARGV.each_slice(2).map { Chain::PathPrice.gather(*_1) }
  [false, true].each { |shared| Chain::BundleWidth.report(runs, shared) }
end
