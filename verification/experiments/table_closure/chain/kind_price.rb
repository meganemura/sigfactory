# frozen_string_literal: true

require_relative "paid_curve"

module Chain
  class KindPrice < Residual
    def initialize(paths, paid)
      @paid = paid
      super(paths)
    end

    def price(key) = @paid.include?(key) ? 1 : 0

    def self.report(runs, shared)
      f = PaidCurve.new(runs, shared)
      keys = f.components.flat_map(&:first)
      budget = f.population / 10
      (1..3).each do |n|
        %i[slot external review].combination(n) do |types|
          paid = keys.select { types.include?(f.kind(_1)) }.to_set
          solver = new(f.ways, paid)
          curve = solver.ranges
          threshold = curve.index { _1.gain * 5 >= f.population * 2 }
          raise "Unreachable" unless threshold
          [0, budget, threshold].each do |k|
            state = curve[k] || curve.last
            inputs = solver.selected(state)
            raise "Over budget" if (inputs & paid).size > k
            f.check(inputs, state.gain)
          end
          p shared: shared, charged: types, zero: curve.first.gain,
            at_budget: (curve[budget] || curve.last).gain, minimum: threshold
        end
      end
    end
  end
end

if $PROGRAM_NAME == __FILE__
  runs = ARGV.each_slice(2).map { Chain::PathPrice.gather(*_1) }
  [false, true].each { |shared| Chain::KindPrice.report(runs, shared) }
end
