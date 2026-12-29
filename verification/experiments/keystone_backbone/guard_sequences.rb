# frozen_string_literal: true

require_relative "guard_projection"

module GuardSequences
  module_function

  def subsets(rows)
    (0..rows.size).flat_map { |size| rows.combination(size).to_a }
  end

  # Positive tests only. Keep one witness for every maximal set of
  # predicates that a row of this label can pass simultaneously.
  def signatures(rows, guards)
    rows.map do |row|
      [row.last, guards.each_index.select { |i| guards[i].include?(row) }]
    end.uniq
  end

  def maximal(signatures)
    signatures.reject do |type, tests|
      signatures.any? { |t, more| t == type && more.size > tests.size && (tests - more).empty? }
    end
  end

  def reusable?(actual, expanded, guards)
    a = signatures(actual, guards)
    signatures(expanded, guards).all? do |type, tests|
      a.any? { |t, real| t == type && (tests - real).empty? }
    end
  end

  def measure(states, inputs)
    universe = (0...states).to_a.product([0, 1])
    tables = subsets(universe)
    counts = Hash.new(0)
    tables.repeated_permutation(inputs) do |fibers|
      rows = fibers.flatten(1).uniq
      box = fibers.flat_map { GuardProjection.rectangle(_1) }.uniq
      real = tables.to_h { |guard| [guard, GuardProjection.labels(rows, guard)] }
      broad = tables.to_h { |guard| [guard, GuardProjection.labels(box, guard)] }
      exact = tables.select { real[_1] == broad[_1] }
      exact.repeated_permutation(2) do |left, right|
        both = left & right
        labels = real.fetch(both)
        possible = broad.fetch(both)
        status = if labels.empty?
                   :empty
                 elsif labels.size > 1
                   :alternative
                 elsif possible.size == 1
                   :forward
                 else
                   :extra
                 end
        counts[status] += 1
        counts[:masked_empty] += 1 if labels.empty? && possible.any?
        counts[:type_only_loss] += 1 if (real[left] & real[right]).size > labels.size
        next unless status == :extra
        counts[[:rows, rows.size]] += 1
        (universe - rows).each do |row|
          result = GuardProjection.labels(rows + [row], both)
          lost = result.size > 1
          raise unless lost == (both.include?(row) && row.last != labels.first)
          counts[lost ? :lost : :kept] += 1
        end
      end
    end
    counts
  end
end

if $PROGRAM_NAME == __FILE__
  p GuardSequences.measure(2, 2)
  p GuardSequences.measure(3, 1)
end
