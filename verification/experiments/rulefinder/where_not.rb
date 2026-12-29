# frozen_string_literal: true

# SQL truth values. nil here represents UNKNOWN.
def sql_and(p, q)
  return false if p == false || q == false
  return nil if p.nil? || q.nil?
  true
end

def retained?(p, q)
  v = sql_and(p, q)
  !v.nil? && !v
end

def panels(truths)
  sets = (1..truths.size).flat_map { |k| truths.combination(k).to_a }
  sets.product(sets).map do |l, r|
    facts = [l, r].flat_map { |s| [true, false, nil].map { s.include?(_1) } }
    [facts, l.product(r).none? { |p, q| retained?(p, q) }]
  end
end

def fits(rows)
  [nil, true, false].repeated_permutation(6).select do |cube|
    rows.all? { |facts, label| cube.zip(facts).all? { |v, b| v.nil? || v == b } == label }
  end
end

binary = fits(panels([true, false]))
train = panels([true, false, nil])
rules = fits(train)
raise unless rules.one?
cube = rules.first
warn "binary=#{binary.size} full=#{rules} safe=#{train.count(&:last)}/#{train.size}"
# Challenge rectangular training with correlated sets of possible evaluations.
pairs = [true, false, nil].repeated_permutation(2).to_a
held = (1..9).flat_map { |n| pairs.combination(n).to_a }
held.each do |rows|
  facts = rows.transpose.flat_map { |s| [true, false, nil].map { s.include?(_1) } }
  raise unless cube.zip(facts).all? { |v, b| v.nil? || v == b } == rows.none? { |p, q| retained?(p, q) }
end
warn "held=#{held.size} safe=#{held.count { |rs| rs.none? { |p, q| retained?(p,q) } }}"
# Shop rows at NULL: IS NULL is true, equality to a scalar is unknown.
raise if retained?(true, true) || retained?(nil, true)
raise unless retained?(true, false) && retained?(nil, false)

atoms = %w[fst snd].product(%w[yes no unknown])
terms = cube.zip(atoms).filter_map do |v, (side, value)|
  "(#{v ? '' : '¬'}∃ r ∈ rows, r.#{side} = .#{value})" unless v.nil?
end
puts <<~LEAN
  inductive Tri where | yes | no | unknown
  def sqlAnd : Tri → Tri → Tri
    | .no, _ | _, .no => .no
    | .yes, .yes => .yes
    | _, _ => .unknown
  def sqlNot : Tri → Tri
    | .yes => .no
    | .no => .yes
    | .unknown => .unknown

  theorem excludesNull (rows : List (Tri × Tri)) :
      (∀ r ∈ rows, sqlNot (sqlAnd r.1 r.2) ≠ .yes) ↔ #{terms.join(" ∧ ")} := by
    have step : ∀ a b, sqlNot (sqlAnd a b) = .yes ↔ a = .no ∨ b = .no := by
      intro a b
      cases a <;> cases b <;> simp [sqlAnd, sqlNot]
    simp only [ne_eq, step]
    grind
  #print axioms excludesNull
LEAN
puts <<~LEAN
  theorem projected {A V : Type} (xs : List A) (field : A → Option V)
      (eval : A → Tri × Tri)
      (safe : ∀ x ∈ xs, field x = none → (eval x).1 ≠ .no ∧ (eval x).2 ≠ .no)
      (x : A) (hx : x ∈ xs)
      (kept : sqlNot (sqlAnd (eval x).1 (eval x).2) = .yes) :
      ∃ v, field x = some v := by
    cases h : field x with
    | some v => exact ⟨v, rfl⟩
    | none =>
      have hs := safe x hx h
      have bad := (excludesNull [eval x]).mpr (by simpa using hs)
      exact False.elim (bad (eval x) (by simp) kept)
  #print axioms projected
LEAN
