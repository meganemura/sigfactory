# frozen_string_literal: true

module QuerySpace
  # Representative source and predicate choices, including foreign elements.
  inputs = (0..3).flat_map { |n| %i[row foreign].repeated_permutation(n).to_a }
  CASES = inputs.flat_map do |xs|
    [true, false].repeated_permutation(xs.size).flat_map do |mask|
      filtered = xs.zip(mask).select(&:last).map(&:first)
      [nil, 0, 1, 2, 4].map do |limit|
        [xs, filtered, limit]
      end
    end
  end

  def self.describe(input, consumer)
    xs, filtered, limit = input
    value = filtered.public_send(consumer, *Array(limit))
    tag = case value
          when nil then :absent
          when Array
            if value.empty? then :empty
            elsif value.include?(:foreign) then :mixed
            else :rows
            end
          else value
          end
    [[!xs.include?(:foreign), !filtered.empty?, limit.nil?, limit == 0], tag]
  end

  WORLDS = CASES.map { describe(_1, :first) }
  FACTS = %w[typed populated scalar zero]

  def self.matches?(cube, w)
    cube.zip(w).all? { |a, b| a.nil? || a == b }
  end

  # Each supported cube has a unique tightest result union.
  def self.infer(rows)
    width = rows.fetch(0).first.size
    raise ArgumentError unless rows.all? { |w, _| w.size == width }
    cubes = [true, false, nil].repeated_permutation(width)
    outcomes = cubes.to_h do |cube|
      [cube, rows.filter_map { |w, t| t if matches?(cube, w) }.uniq.sort]
    end
    outcomes.reject do |cube, target|
      target.empty? || cube.each_index.any? do |i|
        !cube[i].nil? && outcomes.fetch(cube.dup.tap { _1[i] = nil }) == target
      end
    end
  end
end
