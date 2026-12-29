# frozen_string_literal: true

require_relative "paid_curve"

module Chain
  class ComponentPrice < Residual
    def profile(budget)
      raise ArgumentError unless budget.positive?
      groups = components.group_by { |keys, rows| keys.one? && rows.one? ? 0 : keys.size }
      suffix = [Witness.new(0, 0)]
      peaks = groups.transform_values do |parts|
        parts.map { |keys, rows| solve(keys, rows) }
      end
      prefix = peaks.transform_values { |parts| parts.map { |curve| curve.max_by(&:gain) } }
      results = {}
      groups.keys.sort.reverse_each do |limit|
        local = prefix.delete(limit)
        full = (local + prefix.values.flatten).sort_by { -_1.gain }
        totals = [Witness.new(0, 0)]
        full.each { |state| totals << totals.last.combine(state) }
        pool = suffix.take(budget).max_by(&:gain).combine(totals.last)
        pool = pool.tie(suffix.max_by(&:gain))
        separate = suffix.take(budget + 1).each_with_index.map do |state, k|
          state.combine(totals[budget - k] || totals.last)
        end.max_by(&:gain)
        results[limit] = [full.size, totals.last.gain, pool, separate]
        peaks.fetch(limit).each { |curve| suffix = product(suffix, curve).take(budget + 1) }
      end
      [suffix.max_by(&:gain), results.sort.to_h]
    end

    def self.report(runs, shared)
      f = PaidCurve.new(runs, shared)
      solver = new(f.ways)
      base, results = solver.profile(f.population / 10)
      p shared: shared, original: base.gain
      count, maximum = results.values.last.take(2)
      target = (2 * f.population + 4) / 5
      required = count - (maximum - target)
      p minimum_components: required, extra_components: required - f.population / 10
      results.each do |limit, (count, total, pool, separate)|
        p limit: limit, components: count, potential: total, pooled: pool.gain, separate: separate.gain
      end
      checks = [0, 1, results.keys.last]
      [2, 3].each do |i|
        index = results.values.index { _1[i].gain * 5 >= f.population * 2 }
        checks.concat(results.keys.slice([index - 1, 0].max, 2)) if index
      end
      results.slice(*checks).each_value do |_, _, pool, separate|
        [pool, separate].each { |s| f.check(solver.selected(s), s.gain) }
      end
    end
  end
end

if $PROGRAM_NAME == __FILE__
  runs = ARGV.each_slice(2).map { Chain::PathPrice.gather(*_1) }
  [false, true].each { |shared| Chain::ComponentPrice.report(runs, shared) }
end
