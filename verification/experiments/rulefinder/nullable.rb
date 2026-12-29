# frozen_string_literal: true

require_relative "query_space"

# Each record represents a synthetic collection after filtering.
lists = (0..3).flat_map { |n| [nil, false, :tea].repeated_permutation(n).to_a }
cases = lists.product((-4..4).to_a)
rows = cases.map do |xs, i|
  facts = [xs[i].nil?, !xs.include?(nil), i < -xs.size, i < xs.size]
  [facts, xs.fetch(i) { :missing }.equal?(:missing) ? :miss : :hit]
end
warn "cases=#{rows.size} nil=#{rows.select { |w, _| w.first }.map(&:last).tally}"
rules = QuerySpace.infer(rows.uniq)
warn "rules=#{rules.size}"
rules.each { |cube, target| warn "#{cube} => #{target}" }

puts File.read(File.join(__dir__, "NullableModel.txt"))
facts = ["(slot xs i).join = none", "none ∉ xs", "i < -(xs.length : Int)", "i < (xs.length : Int)"]
rules.each_with_index do |(cube, target), k|
  guards = facts.zip(cube).filter_map { |f, b| "(#{b ? '' : '¬'}(#{f}))" unless b.nil? }
  goal = target.map { "(slot xs i).isSome = #{_1 == :hit}" }.join(" ∨ ")
  puts <<~LEAN
    theorem nullable_#{k} {V : Type} (xs : List (Option V)) (i : Int) :
        #{(guards + [goal]).join(" → ")} := by
      have h := observations xs i
      grind
    #print axioms nullable_#{k}
  LEAN
end
