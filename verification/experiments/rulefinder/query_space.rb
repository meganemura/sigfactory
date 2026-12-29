# frozen_string_literal: true

module QuerySpace
  # Representative source and predicate choices, including foreign elements.
  inputs = (0..3).flat_map { |n| %i[row foreign].repeated_permutation(n).to_a }
  WORLDS = inputs.flat_map do |xs|
    [true, false].repeated_permutation(xs.size).flat_map do |mask|
      filtered = xs.zip(mask).select(&:last).map(&:first)
      [nil, 0, 1, 2, 4].map do |limit|
        value = limit ? filtered.take(limit) : filtered.first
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
    end
  end
  FACTS = %w[typed populated scalar zero]
  CUBES = [true, false, nil].repeated_permutation(FACTS.size).to_a

  def self.matches?(cube, w)
    cube.zip(w).all? { |a, b| a.nil? || a == b }
  end

  # Each supported cube has a unique tightest result union.
  def self.infer(rows)
    outcomes = CUBES.to_h do |cube|
      [cube, rows.filter_map { |w, t| t if matches?(cube, w) }.uniq.sort]
    end
    outcomes.reject do |cube, target|
      target.empty? || cube.each_index.any? do |i|
        !cube[i].nil? && outcomes.fetch(cube.dup.tap { _1[i] = nil }) == target
      end
    end
  end
end
