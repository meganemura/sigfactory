# frozen_string_literal: true

# Count summaries include discarded elements and the unfiltered size as controls.
methods = %i[empty? any? none? all? one?]
counts = { size: ->(xs) { xs.size }, nils: ->(xs) { xs.count(nil) },
           falses: ->(xs) { xs.count(false) }, discard: ->(xs) { xs.count { |v| !v } }, kept: ->(xs) { xs.count(&:itself) } }
atoms = counts.keys.product((1..3).to_a, [false, true])
candidates = (0..2).flat_map { |n| atoms.combination(n).to_a }
def matches?(guard, facts)
  guard.all? { |key, k, polarity| (facts.fetch(key) >= k) == polarity }
end

def sample(xs, counts, methods)
  ys = xs.map(&:itself)
  [counts.transform_values { _1.call(xs) }, methods.map { ys.public_send(_1) }]
end
values = [nil, false, 0, :tea]
train = (0..4).flat_map { |n| values.repeated_permutation(n).to_a }.map { sample(_1, counts, methods) }
held = [nil, false, 0, "", []].repeated_permutation(5).map { sample(_1, counts, methods) }
warn "#{train.size} training #{held.size} testing #{candidates.size} conjunctions per polarity"
puts File.read(File.join(__dir__, "FilterModel.txt"))
puts File.read(File.join(__dir__, "PredicateModel.txt"))
puts <<~LEAN
  theorem anyCount {A : Type} (p : A → Bool) (ys : List A) :
      ys.any p = decide (1 ≤ (ys.filter p).length) := by
    induction ys with
    | nil => rfl
    | cons a ys ih => cases h : p a <;> simp [h, ih]
  theorem allCount {A : Type} (p : A → Bool) (ys : List A) :
      ys.all p = decide (¬ 1 ≤ (ys.filter (fun x => !p x)).length) := by
    induction ys with
    | nil => rfl
    | cons a ys ih => cases h : p a <;> simp [h, ih]
LEAN
methods.each_with_index do |name, j|
  fits = [true, false].product(candidates).select do |polarity, guard|
    train.all? { |facts, labels| matches?(guard, facts) == (labels[j] == polarity) }
  end
  shortest = fits.select { |_, g| g.size == fits.map { _1.last.size }.min }
  polarity, guard = shortest.first
  raise unless held.all? { |facts, labels| matches?(guard, facts) == (labels[j] == polarity) }
  ambiguous = held.group_by { |f, _| f[:kept].positive? }.values.count { |rs| rs.map { _1.last[j] }.uniq.size > 1 }
  warn "#{name} #{shortest.inspect}, ambiguous presence groups=#{ambiguous}"
  lean_name = name.to_s.delete_suffix("?")
  terms = guard.map do |key, k, positive|
    seq = { size: "ys", kept: "(ys.filter truthy)", discard: "(ys.filter (fun x => !truthy x))" }.fetch(key)
    "(#{positive ? '' : '¬'}(#{k} ≤ #{seq}.length))"
  end
  differences = [nil, false, 0, "", []].repeated_permutation(5).count do |xs|
    xs.public_send(name) != xs.filter_map(&:itself).public_send(name)
  end
  warn "differences=#{differences}"
  puts <<~LEAN
    theorem mapped_#{lean_name} {A V : Type} (xs : List A) (block : A → Value V) :
        let ys := xs.map block
        eval_#{lean_name} ys = #{polarity} ↔ #{terms.join(" ∧ ")} := by
      dsimp only
      generalize xs.map block = ys
      unfold eval_#{lean_name}
      simp [#{%w[List.isEmpty_iff anyCount anyCount allCount].at(j)}] <;> grind
    #print axioms mapped_#{lean_name}
  LEAN
end
