# frozen_string_literal: true

require_relative "continuation"

module Chain
  class DirectTie < Residual
    Plan = Data.define(:gain, :bits, :direct) do
      # Conditioned choices can appear in several residual subproblems.
      def combine(other) = Plan.new(gain + other.gain, bits | other.bits, direct | other.direct)

      def tie(other)
        return gain > other.gain ? self : other unless gain == other.gain
        direct.bit_count <= other.direct.bit_count ? self : other
      end
    end

    def leaf(primary, secondary, selected)
      state = super
      Plan.new(state.gain, state.bits, state.bits & @mask)
    end

    def ranges
      @mask = ways.keys.sum { @bit.fetch(_1, 0) }
      dp = components.map { |keys, rows| solve(keys, rows) }.reduce { |a,b| product(a,b) }
      best = dp.first
      dp.map { |s| best = best.tie(s) }
    end
  end
end

if $PROGRAM_NAME == __FILE__
  runs = ARGV.each_slice(2).map { Chain::PathPrice.gather(*_1) }
  [false, true].each do |shared|
    f = Chain::Continuation.new(runs, shared)
    f.report(shared, strategy: Chain::DirectTie) do |curve, direct, maximum|
      raise "Primary changed" unless curve.map(&:gain) == Chain::Residual.new(f.ways).ranges.map(&:gain)
      raise "Unattained upper bound" unless maximum == f.ways.size - direct
    end
  end
end
