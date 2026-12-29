# frozen_string_literal: true

require_relative "separate_packing"

module Chain
  class RoundedPrice < Residual
    def initialize(paths, fixed, width, slack, &kind)
      super(paths)
      @width, @slack = width, slack
      @prices = @bit.to_h do |key, bit|
        type = kind.call(key)
        [key, [type == fixed ? width : 1, type == :review ? 1 : 0, bit]]
      end
    end

    # At fixed gain and review remainder the cheapest total weight
    # dominates under every future addition, including final rounding.
    def put(out, gain, remainder, cost, bits)
      key = [gain, remainder % @width]
      out[key] = [cost, bits] unless out.key?(key) && out[key].first <= cost
    end

    def trim(out)
      floor = out.keys.map(&:first).max - @slack
      out.delete_if { |(gain, _), _| gain < floor }
    end

    def join(a, b)
      out = {}
      floor = a.keys.map(&:first).max + b.keys.map(&:first).max - @slack
      a.each do |(g, r), (c, bits)|
        b.each do |(h, s), (d, mask)|
          put(out, g+h, r+s, c+d, bits | mask) if g+h >= floor
        end
      end
      out
    end

    def table(keys, rows)
      groups, freq = partition_rows(keys, rows)
      return { [rows.size, 0] => [0, 0] } if freq.empty?
      if groups.size > 1
        return groups.map { |s, ids| table(s.to_a, rows.slice(*ids)) }.reduce { |a,b| join(a,b) }
      end
      key = freq.max_by(&:last).first
      rest = freq.keys - [key]
      out = table(rest, reduce_rows(rows, key, false))
      cost, rem, bit = @prices.fetch(key)
      table(rest, reduce_rows(rows, key, true)).each do |(g,r), (c,b)|
        put(out, g, r+rem, c+cost, b | bit)
      end
      trim(out)
    end

    def rounded
      raise "Cross-application component" unless components.all? { |keys, _| keys.map(&:first).uniq.one? }
      groups = components.group_by { |keys, _| keys.first.first }.transform_values do |parts|
        parts.map { |keys, rows| table(keys, rows) }
      end
      groups.values.map do |tables|
        out = {}
        tables.reduce { |a,b| join(a,b) }.each do |(g,r), (c,b)|
          put(out, g, 0, (c-r).ceildiv(@width) + (r.zero? ? 0 : 1), b)
        end
        out
      end.reduce { |a,b| join(a,b) }
    end
  end
end

module Chain
  class RoundedPrice
    def self.report(runs, shared)
      f = PaidCurve.new(runs, shared)
      goal = (2 * f.population).ceildiv(5)
      slack = Residual.new(f.ways).ranges.last.gain - goal
      %i[external slot].each do |fixed|
        width = shared ? 13 : 16
        loop do
          solver = new(f.ways, fixed, width, slack, &f.method(:kind))
          curve = solver.rounded
          (gain, _), (cost, bits) = curve.min_by { |(g, _), (c, _)| [c, -g] }
          raise "Outside target" if gain < goal
          inputs = solver.selected(Witness.new(gain, bits))
          actual = SeparatePacking.cost(inputs, fixed, width, local: true, &f.method(:kind))
          raise "Wrong rounding" unless cost == actual
          p shared: shared, fixed: fixed, width: width, cost: cost, gain: gain, counts: f.check(inputs, gain)
          break if cost <= f.population / 10
          width += 1
          raise "No witness" if width > 18
        end
      end
    end
  end
end

if $PROGRAM_NAME == __FILE__
  runs = ARGV.each_slice(2).map { Chain::PathPrice.gather(*_1) }
  [false, true].each { |shared| Chain::RoundedPrice.report(runs, shared) }
end
