# frozen_string_literal: true

require_relative 'query_space'
worlds = QuerySpace::WORLDS
facts = QuerySpace::FACTS
# Group tags by observable outer shape. Keep unions within a shape family.
families = [%i[absent row], %i[empty rows]]
families = [worlds.map(&:last).uniq.sort] if ARGV == ["--all"]
puts File.read(File.join(__dir__, "QueryModel.txt"))
warn "#{worlds.size} inputs, #{worlds.uniq.size} feature/tag rows"
rules = QuerySpace.infer(worlds.uniq)
families.each do |family|
  (1..family.size).flat_map { family.combination(_1).to_a }.each do |target|
    minimal = rules.select { |_, result| result == target.sort }.keys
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
