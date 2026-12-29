# frozen_string_literal: true

# Representative source and predicate choices, including foreign elements.
inputs = (0..3).flat_map { |n| %i[row foreign].repeated_permutation(n).to_a }
worlds = inputs.flat_map do |xs|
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
facts = %w[typed populated scalar zero]
cubes = [true, false, nil].repeated_permutation(facts.size).to_a
# Group tags by observable outer shape. Keep unions within a shape family.
families = [%i[absent row], %i[empty rows]]
families = [worlds.map(&:last).uniq.sort] if ARGV == ["--all"]
puts File.read(File.join(__dir__, "QueryModel.txt"))
warn "#{worlds.size} inputs, #{worlds.uniq.size} feature/tag rows"
rows = worlds.uniq
families.each do |family|
  (1..family.size).flat_map { family.combination(_1).to_a }.each do |target|
    valid = cubes.select do |cube|
      outcomes = rows.filter_map { |w, t| t if cube.zip(w).all? { |a, b| a.nil? || a == b } }.uniq
      outcomes.sort == target.sort
    end
    minimal = valid.reject do |c|
      c.each_index.any? { |i| !c[i].nil? && valid.include?(c.dup.tap { _1[i] = nil }) }
    end
    minimal.each_with_index do |cube, i|
      warn "#{target} #{cube.inspect}"
      name = "query_#{target.join('_')}_#{i}"
      args = facts.zip(cube).filter_map { |k, v| "(h#{k} : #{k} = #{v})" unless v.nil? }
      goal = target.map { "answer = .#{_1}" }.join(" ∨ ")
      puts <<~LEAN
        theorem #{name} (typed populated scalar zero : Bool)
            #{args.join(" ")} (answer : Tag)
            (run : Run typed populated scalar zero answer) : #{goal} := by
          cases run <;> grind
        #print axioms #{name}
      LEAN
    end
  end
end
