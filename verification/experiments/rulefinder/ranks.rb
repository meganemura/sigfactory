# frozen_string_literal: true

# One marked row survives. Other rows are required or optional independently.
def observations(max_size)
  (0..max_size).flat_map do |size|
    [true, false].repeated_permutation(size).flat_map do |flags|
      (0..size).map do |cut|
        sides = [flags.take(cut), flags.drop(cut)]
        names = []
        [true, false].repeated_permutation(size).each do |kept|
          next unless flags.zip(kept).all? { |must, yes| !must || yes }

          xs = kept.map { |yes| :tea if yes }.insert(cut, :bad).compact
          names.concat((-xs.size...xs.size).select { |i| xs[i] == :bad })
        end
        [sides, names.uniq.sort]
      end
    end
  end
end
train = observations(3)
test = observations(6).drop(train.size)
expressions = (-2..2).to_a.repeated_permutation(3).to_a
def bound(expr, side)
  a, b, c = expr
  a * side.count(true) + b * side.size + c
end
solutions = [0, 1].map do |side|
  [:min, :max].map do |op|
    candidates = expressions.select do |expr|
      train.all? do |sides, names|
        bound(expr, sides[side]) == names.select { |i| i.negative? == (side == 1) }.public_send(op)
      end
    end
    raise unless candidates.one?
    candidates.first
  end
end
warn "train #{train.size}, test #{test.size}, endpoints #{solutions.inspect}"
lost = 0
(train + test).each do |sides, names|
  prediction = solutions.zip(sides).flat_map do |(lo, hi), side|
    (bound(lo, side)..bound(hi, side)).to_a
  end
  raise unless prediction.sort == names
  lost += names.size - 2
end
warn "extra aliases beyond fixed positions: #{lost}"

def lean_bound(expr, side)
  a, b, c = expr
  "(#{a}) * required #{side} + (#{b}) * (#{side}.length : Int) + (#{c})"
end
terms = solutions.zip(%w[left right]).map do |(lo, hi), side|
  "(#{lean_bound(lo, side)} ≤ i ∧ i ≤ #{lean_bound(hi, side)})"
end
puts <<~LEAN
  def required : List Bool → Int
    | [] => 0
    | m :: ms => required ms + (if m then 1 else 0)

  def reachable : List Bool → Int → Prop
    | [], k => k = 0
    | m :: ms, k => reachable ms (k - 1) ∨ (m = false ∧ reachable ms k)

  theorem feasible (ms : List Bool) : required ms ≤ (ms.length : Int) := by
    induction ms with
    | nil => simp [required]
    | cons m ms ih => cases m <;> simp [required] <;> omega

  theorem counts (ms : List Bool) (k : Int) :
      reachable ms k ↔ required ms ≤ k ∧ k ≤ ms.length := by
    induction ms generalizing k with
    | nil => simp [reachable, required]; omega
    | cons m ms ih =>
      have h := feasible ms
      cases m <;> simp [required, reachable, ih] <;> omega

  def inferred (left right : List Bool) (i : Int) : Prop :=
    #{terms.join(" ∨ ")}

  theorem exact_ranks (left right : List Bool) (i : Int) :
      inferred left right i ↔
      ∃ l r, reachable left l ∧ reachable right r ∧ (i = l ∨ i = l - (l + 1 + r)) := by
    simp only [counts]
    conv => lhs; simp [inferred]
    constructor
    · rintro (h | h)
      · exact ⟨i, required right, by have := feasible right; omega⟩
      · exact ⟨required left, -1 - i, by have := feasible left; omega⟩
    · rintro ⟨l, r, h⟩
      omega

  #print axioms exact_ranks
LEAN

puts <<~LEAN
  theorem reject_all (left right : List Bool) (js : List Int) :
      (∀ i ∈ js, ¬inferred left right i) ↔
      ∀ l r, reachable left l → reachable right r →
        l ∉ js ∧ l - (l + 1 + r) ∉ js := by
    constructor
    · intro avoid l r hl hr
      exact ⟨fun h => avoid _ h ((exact_ranks _ _ _).mpr ⟨l, r, hl, hr, .inl rfl⟩),
        fun h => avoid _ h ((exact_ranks _ _ _).mpr ⟨l, r, hl, hr, .inr rfl⟩)⟩
    · intro avoid i hi h
      obtain ⟨l, r, hl, hr, eq⟩ := (exact_ranks _ _ _).mp h
      rcases eq with e | e
      · exact (avoid l r hl hr).1 (e ▸ hi)
      · exact (avoid l r hl hr).2 (e ▸ hi)

  #print axioms reject_all
LEAN
