# frozen_string_literal: true

require_relative "reserved_order"

module Chain
  class Continuation < ReservedOrder
    # Previously reached targets may themselves be chosen later.
    # Retain them as empty proofs whenever they occur as candidates.
    def self.residual(rows, prefix)
      rest = {}
      rows.each do |id, paths|
        next if prefix.include?(id)
        rest[id] = Supports.minimal(paths.map { _1 - prefix })
      end
      rest
    end

    def self.attach(rest)
      pending, earned = rest.partition { |_, paths| !paths.first.empty? }.map(&:to_h)
      inputs = pending.values.flatten.reduce(Set.new, :|)
      active = earned.slice(*inputs.to_a)
      [pending.merge(active), earned.size - active.size]
    end

    def report(shared, strategy: Residual)
      budget = population / 10
      goal = (population * 2).ceildiv(5)
      solver = strategy.new(ways)
      exact = solver.ranges
      prefix = solver.selected(exact.fetch(budget))
      check(prefix, exact[budget].gain)
      rest, constant = Continuation.attach(Continuation.residual(ways, prefix))
      suffix = ContinuationSolver.new(rest)
      curve = suffix.ranges
      raise "Baseline" unless curve.first.gain + constant == exact[budget].gain
      threshold = curve.index { _1.gain + constant >= goal }
      [threshold, curve.index(curve.last)].compact.each do |k|
        inputs = suffix.selected(curve[k])
        raise "Bad suffix" unless inputs.disjoint?(prefix) && inputs.size <= k
        check(inputs | prefix, curve[k].gain + constant)
      end
      direct = (prefix & ways.keys).size
      yield exact, direct, curve.last.gain + constant if block_given?
      p shared: shared, prefix: prefix.size, gain: exact[budget].gain, direct: direct,
        threshold: threshold && budget + threshold, maximum: curve.last.gain + constant
    end
  end

  class ContinuationSolver < Residual
    def ranges
      ways.empty? ? [Witness.new(0, 0)] : super
    end

    def components
      # Empty proofs have no sources, but belong to the component
      # containing their own id because choosing it forfeits credit.
      ordinary, earned = ways.partition { |_, paths| !paths.first.empty? }.map(&:to_h)
      f = Frontier.new
      f.ways.merge!(ordinary)
      f.components.map { |keys, rows| [keys, rows.merge(earned.slice(*keys))] }
    end
  end
end

if $PROGRAM_NAME == __FILE__
  runs = ARGV.each_slice(2).map { Chain::PathPrice.gather(*_1) }
  [false, true].each { |shared| Chain::Continuation.new(runs, shared).report(shared) }
end
