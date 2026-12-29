# frozen_string_literal: true

require_relative "kind_price"

module Chain
  class ProofReuse
    def self.frequency(rows, mandatory:)
      counts = Hash.new(0)
      rows.each_value do |paths|
        keys = mandatory ? paths.reduce(:&) : paths.reduce(:|)
        keys.each { |key| counts[key] += 1 }
      end
      counts
    end

    def self.restrict(rows, eligible)
      rows.each_with_object({}) do |(id, paths), out|
        kept = paths.select { _1.subset?(eligible) }
        out[id] = kept unless kept.empty?
      end
    end

    def self.report(runs, shared)
      f = PaidCurve.new(runs, shared)
      budget = f.population / 10
      goal = (2 * f.population).ceildiv(5)
      possible = frequency(f.ways, mandatory: false)
      p shared: shared, rows: f.ways.size, proofs: f.ways.values.sum(&:size), choices: possible.size
      [true, false].each do |mandatory|
        counts = frequency(f.ways, mandatory: mandatory)
        eligible = counts.select { |_, n| n >= 2 }.keys.to_set
        rest = possible.keys.to_set - eligible
        restricted = Residual.new(restrict(f.ways, eligible))
        states = restricted.ranges
        best = states[budget] || states.last
        [best, states.last].each do |state|
          inputs = restricted.selected(state)
          raise "Unexpected input" unless inputs.subset?(eligible)
          f.check(inputs, state.gain)
        end
        paid = KindPrice.new(f.ways, rest)
        curve = paid.ranges
        raise "Free limit mismatch" unless curve.first.gain == states.last.gain
        minima = [best.gain, (curve[budget] || curve.last).gain, goal].uniq.to_h do |target|
          k = curve.index { _1.gain >= target }
          inputs = paid.selected(curve.fetch(k))
          raise "Wrong cost" unless (inputs & rest).size == k
          f.check(inputs, curve[k].gain)
          [target, k]
        end
        p mandatory: mandatory, eligible: eligible.map { f.kind(_1) }.tally,
          at_budget: best.gain, saturation: states.last.gain, first: states.index(states.last),
          free_reuse_at_budget: (curve[budget] || curve.last).gain, other_inputs: minima
      end
    end
  end
end

if $PROGRAM_NAME == __FILE__
  runs = ARGV.each_slice(2).map { Chain::PathPrice.gather(*_1) }
  [false, true].each { |shared| Chain::ProofReuse.report(runs, shared) }
end
