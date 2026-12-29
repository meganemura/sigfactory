# frozen_string_literal: true

# Mutate one source position. Infer which requests expose the mutation.
points = (1..4).flat_map do |n|
  (0...n).to_a.product((-6..6).to_a).map do |k, i|
    xs = Array.new(n, :tea)
    xs[k] = false
    [n, k, i, xs.values_at(i).include?(false)]
  end
end
expressions = (-2..2).to_a.repeated_permutation(3).to_a
def evaluate(expr, n, k)
  a, b, c = expr
  a * k + b * n + c
end
matches = expressions.to_h do |expr|
  [expr, points.map { |n, k, i, _| evaluate(expr, n, k) == i }]
end
target = points.map(&:last)
fits = (1..2).map do |size|
  expressions.combination(size).select do |group|
    target.each_index.all? { |j| group.any? { |expr| matches[expr][j] } == target[j] }
  end
end
warn "#{points.size} mutations, #{fits.map(&:size)} fits"
raise unless fits.first.empty? && fits.last.one?
pair = fits.last.first
warn "aliases #{pair.inspect}"

require_relative "query_space"
reference = nil
[3, 5].each do |n|
  lists = (n == 3 ? 0..3 : 5..5).flat_map { |size| [nil, false, :tea].repeated_permutation(size).to_a }
  requests = (0..2).flat_map { |size| (-(n + 1)..(n + 1)).to_a.repeated_permutation(size).to_a }
  rows = []
  losses = 0
  lists.product(requests, [[:tea], [:tea, nil]]).each do |xs, js, accepted|
    bad = xs.each_index.reject { |k| accepted.include?(xs[k]) }
    clear = pair.map { |expr| bad.none? { |k| js.include?(evaluate(expr, xs.size, k)) } }
    bounded = js.all? { |i| (-xs.size...xs.size).cover?(i) }
    nullable = accepted.include?(nil)
    safe = xs.values_at(*js).all? { accepted.include?(_1) }
    rows << [clear + [bounded, nullable], safe ? :safe : :unsafe]
    next unless safe

    losses += 1 unless bad.empty? || js.none? { |i| (-xs.size...xs.size).cover?(i) }
  end
  rules = QuerySpace.infer(rows.uniq)
  reference ||= rules
  rows.uniq.each do |w, tag|
    predicted = reference.any? { |cube, tags| tags == [:safe] && QuerySpace.matches?(cube, w) }
    raise unless predicted == (tag == :safe)
  end
  raise unless rules == reference
  warn "panel #{n}: #{rows.size}, safe #{rows.count { _1.last == :safe }}, missed #{losses}, #{rules.inspect}"
end

puts File.read(File.join(__dir__, "NullableModel.txt"))
pair.each_with_index do |(a, b, c), j|
  puts "def alias#{j} (n k : Int) := (#{a}) * k + (#{b}) * n + (#{c})"
end
puts <<~LEAN
  def avoids {V : Type} (xs : List (Option V)) (js : List Int)
      (P : Option V → Prop) (f : Int → Int → Int) : Prop :=
    ∀ (k : Nat) (h : k < xs.length), f xs.length k ∈ js → P xs[k]

  def bounded {V : Type} (xs : List V) (js : List Int) : Prop :=
    ∀ i ∈ js, -(xs.length : Int) ≤ i ∧ i < xs.length
LEAN
features = ["avoids xs js P alias0", "avoids xs js P alias1", "bounded xs js", "P none"]
terms = reference.filter_map do |cube, tags|
  next unless tags == [:safe]
  cube.zip(features).filter_map { |bit, f| "(#{bit ? '' : '¬'}#{f})" unless bit.nil? }.join(" ∧ ")
end
puts <<~LEAN
  def inferred {V : Type} (xs : List (Option V)) (js : List Int) (P : Option V → Prop) :=
    #{terms.map { "(#{_1})" }.join(" ∨ ")}

  theorem slot_at {V : Type} (xs : List V) (k : Nat) (h : k < xs.length) (i : Int)
      (alt : i = alias0 xs.length k ∨ i = alias1 xs.length k) :
      slot xs i = some xs[k] := by
    simp [alias0, alias1] at alt
    unfold slot
    have eq : (if i < 0 then i + (xs.length : Int) else i) = (k : Int) := by
      split <;> omega
    rw [eq]
    simp [h]

  theorem exact_selection {V : Type} (xs : List (Option V)) (js : List Int)
      (P : Option V → Prop) :
      inferred xs js P ↔ ∀ y ∈ js.map (fun i => (slot xs i).join), P y := by
    simp only [List.forall_mem_map, inferred, ← and_or_left]
    constructor
    · rintro ⟨a, b, c⟩ i hi
      by_cases valid : -(xs.length : Int) ≤ i ∧ i < xs.length
      · let j := if i < 0 then i + (xs.length : Int) else i
        have hj : 0 ≤ j ∧ j < xs.length := by unfold j; split <;> omega
        have hk : j.toNat < xs.length := by omega
        have alt : i = alias0 xs.length j.toNat ∨ i = alias1 xs.length j.toNat := by
          simp [alias0, alias1]
          unfold j
          split <;> omega
        rw [slot_at xs j.toNat hk i alt]
        rcases alt with h | h
        · exact a _ hk (h ▸ hi)
        · exact b _ hk (h ▸ hi)
      · rcases slot_spec xs i with ⟨e, _⟩ | ⟨lo, up, _⟩
        · rw [e]
          exact c.resolve_left (fun h => valid (h i hi))
        · exact False.elim (valid ⟨lo, up⟩)
    · intro safe
      refine ⟨?_, ?_, ?_⟩
      · intro k hk hi
        have h := safe _ hi
        rw [slot_at xs k hk _ (.inl rfl)] at h
        exact h
      · intro k hk hi
        have h := safe _ hi
        rw [slot_at xs k hk _ (.inr rfl)] at h
        exact h
      · by_cases ok : P none
        · exact .inr ok
        left
        intro i hi
        rcases slot_spec xs i with ⟨e, _⟩ | ⟨lo, up, _⟩
        · have h := safe i hi
          rw [e] at h
          exact False.elim (ok h)
        · exact ⟨lo, up⟩

  #print axioms exact_selection
LEAN
