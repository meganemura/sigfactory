# frozen_string_literal: true

module SupportFamilies
  module_function
  # Choose three distinct inputs, each absent from its assigned row.
  def distance(sets, n)
    best = nil
    sets.combination(3) do |rows|
      (0...n).to_a.permutation(3) do |inputs|
        next unless inputs.each_index.all? { |i| rows[i][inputs[i]].zero? }
        cost = 6 - rows.sum { |s| inputs.sum { |h| s[h] } }
        best = cost if !best || cost < best
      end
    end
    best
  end


  def interval?(sets, n)
    (0...n).to_a.permutation.any? do |order|
      sets.all? do |s|
        positions = order.each_index.select { |i| s[order[i]] == 1 }
        positions.empty? || positions.last - positions.first + 1 == positions.size
      end
    end
  end

  def helly?(sets, domain)
    (3..sets.size).all? do |k|
      sets.combination(k).all? do |group|
        group.reduce(domain, :&) != 0 || group.combination(2).any? { |a, b| (domain & a & b).zero? }
      end
    end
  end

  def triangle?(sets)
    sets.combination(3).any? do |a, b, c|
      (a & b & ~c) != 0 && (a & c & ~b) != 0 && (b & c & ~a) != 0
    end
  end

  def widen(sets, n)
    sets.each_index do |i|
      n.times do |h|
        next if sets[i][h] == 1
        copy = sets.dup
        copy[i] |= 1 << h
        yield copy
      end
    end
  end

  def measure(n, m)
    full = (1 << n) - 1
    counts = Hash.new(0)
    (0..full).to_a.combination(m) do |sets|
      category = if !helly?(sets, full)
                   :unsafe
                 elsif triangle?(sets)
                   :fragile
                 elsif interval?(sets, n)
                   :interval
                 else
                   :robust_other
                 end
      counts[category] += 1
      unless triangle?(sets)
        widen(sets, n) { |w| counts[:created] += 1 if triangle?(w) }
      end
      (1..full).each do |domain|
        if sets.reduce(domain, :&) != 0
          counts[:alternative] += 1
        elsif sets.combination(2).any? { |a, b| (domain & a & b).zero? }
          counts[:forward] += 1
        else
          counts[:extra] += 1
          widen(sets, n) do |w|
            counts[w.reduce(domain, :&).zero? ? :kept : :lost] += 1
          end
        end
      end
    end
    counts
  end
end

if $PROGRAM_NAME == __FILE__
  p SupportFamilies.measure(4, 4)
  p (0..15).to_a.combination(4).map { |sets| SupportFamilies.distance(sets, 4) }.tally
end
