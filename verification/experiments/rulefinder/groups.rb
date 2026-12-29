# frozen_string_literal: true

# Keep the marked row and vary the number of rows emitted by each neighbor.
def samples(widths, max)
  widths.to_a.product((0..max).to_a, (0..max).to_a, [1, -1]).map do |w, must, optional, sign|
    names = [true, false].repeated_permutation(optional).map do |mask|
      kept = [true] * must + mask
      tea = kept.flat_map { |yes| yes ? Array.new(w, :tea) : [] }
      xs = sign == 1 ? tea + [:bad] : [:bad] + tea
      (sign == 1 ? 0...xs.size : -xs.size...0).find { |i| xs[i] == :bad }
    end.uniq.sort
    [w, must, optional, sign, names]
  end
end

def predict(expr, w, m, o, sign)
  a, b, c, d = expr
  step = a * w + b
  return [] unless step.positive?

  (m..m + o).map { |k| sign * k * step + (sign == 1 ? c : d) }.sort
end

train = samples(1..3, 2)
test = samples(4..7, 5)
fits = (-2..2).to_a.repeated_permutation(4).select do |expr|
  train.all? { |w, m, o, s, names| predict(expr, w, m, o, s) == names }
end
raise unless fits.one?
warn "train=#{train.size} test=#{test.size} expression=#{fits.first}"
holes = test.sum do |w, m, o, sign, names|
  raise unless predict(fits.first, w, m, o, sign) == names
  names.last - names.first + 1 - names.size
end
warn "spurious interval positions=#{holes}"

a, b, c, d = fits.first
puts <<~LEAN
  def groupNames (w : Int) (left right : List Bool) (i : Int) : Prop :=
    (∃ k, required left ≤ k ∧ k ≤ left.length ∧ i = k * (#{a} * w + #{b}) + (#{c})) ∨
    (∃ k, required right ≤ k ∧ k ≤ right.length ∧ i = -k * (#{a} * w + #{b}) + (#{d}))

  theorem groups_exact (w : Int) (left right : List Bool) (i : Int) :
      groupNames w left right i ↔
      ∃ l r, reachable left l ∧ reachable right r ∧
        (i = l * w ∨ i = l * w - (l * w + 1 + r * w)) := by
    simp only [counts, groupNames, Int.one_mul, Int.add_zero, Int.neg_mul]
    constructor
    · rintro (⟨l, lo, hi, eq⟩ | ⟨r, lo, hi, eq⟩)
      · exact ⟨l, required right, ⟨lo, hi⟩, ⟨Int.le_refl _, feasible right⟩, .inl eq⟩
      · exact ⟨required left, r, ⟨Int.le_refl _, feasible left⟩, ⟨lo, hi⟩, .inr (by omega)⟩
    · rintro ⟨l, r, hl, hr, eq | eq⟩
      · exact .inl ⟨l, hl.1, hl.2, eq⟩
      · exact .inr ⟨r, hr.1, hr.2, by omega⟩

  theorem group_residue (w : Int) (left right : List Bool) (i : Int)
      (h : groupNames w left right i) : w ∣ i ∨ w ∣ i + 1 := by
    rcases (groups_exact w left right i).mp h with ⟨l, r, _, _, eq | eq⟩
    · exact .inl ⟨l, by rw [eq, Int.mul_comm]⟩
    · exact .inr ⟨-r, by rw [Int.mul_neg, Int.mul_comm w r]; omega⟩

  #print axioms groups_exact
  #print axioms group_residue
LEAN

# Unequal widths can expose a position skipped by a fixed-width model.
mixed = [true, false].repeated_permutation(2).map do |keep|
  xs = [2, 3].zip(keep).flat_map { |width, yes| yes ? Array.new(width, :tea) : [] }
  (xs + [:bad]).index(:bad)
end.sort
raise unless mixed == [0, 2, 3, 5]
warn "widths 2,3 actual #{mixed}, predicted at width 2 #{predict(fits.first, 2, 0, 2, 1)}"
