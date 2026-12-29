# frozen_string_literal: true

require_relative "key_probes"

puts <<~LEAN
  def hit (b : Bool) (xs : List (K × Bool)) : Prop :=
    ∃ k, (k,b) ∈ scan [] xs

  theorem extendHit (b : Bool) (x z : List (K × Bool)) :
      hit b (x ++ z) ↔ hit b x ∨
      ∃ k, (k,b) ∈ scan [] z ∧ k ∉ keysOf (scan [] x) := by
    unfold hit
    rw [← mergeExact]
    simp [mergeKeys, keysOf, exists_or]

  theorem probeHit (b : Bool) (x y : List (K × Bool)) :
      (∀ z, hit b (x ++ z) ↔ hit b (y ++ z)) ↔
      ((hit b x ↔ hit b y) ∧ ∀ k, hit b (x ++ [(k,b)]) ↔ hit b (y ++ [(k,b)])) := by
    constructor
    · intro h
      exact ⟨by simpa using h [], fun k => h [(k,b)]⟩
    · rintro ⟨h, g⟩ z
      simp only [extendHit] at g ⊢
      by_cases a : hit b x
      · simp [a, h.mp a]
      · have c := mt h.mpr a
        simp [a, c, scan] at g
        simp [a, c, g]

  theorem hitAny (x : List (K × Bool)) :
      (scan [] x).any Prod.snd = true ↔ hit true x := by
    simp [hit, List.any_eq_true]
  theorem hitNone (x : List (K × Bool)) :
      (!(scan [] x).any Prod.snd) = true ↔ ¬hit true x := by
    rw [← hitAny]
    simp
  theorem hitAll (x : List (K × Bool)) :
      (scan [] x).all Prod.snd = true ↔ ¬hit false x := by
    simp [hit, List.all_eq_true]
  theorem flipHit {p q : Prop} : (¬p ↔ ¬q) ↔ (p ↔ q) := by grind
  theorem emptyProbe (x y : List (K × Bool)) :
      (∀ z, (scan [] (x ++ z)).isEmpty = (scan [] (y ++ z)).isEmpty) ↔
      (scan [] x).isEmpty = (scan [] y).isEmpty := by
    constructor
    · intro h
      simpa using h []
    · intro h z
      rw [← mergeExact, ← mergeExact]
      generalize scan [] x = l, scan [] y = r at *
      cases l <;> cases r <;> simp_all [mergeKeys]
  #print axioms emptyProbe
LEAN

%w[empty any none all].each do |op|
  fits = (1..4).map { |n| signatures(n, "#{op}?".to_sym).first }
  if op == "empty"
    raise unless fits.all? { _1 == [[]] }
    next
  end
  bit = fits.last.last.first.last
  raise unless fits.each_with_index.all? { |f, i| f == [[]] + (0..i).map { |k| [[k, bit]] } }
  expr = { "any" => "ys.any Prod.snd", "none" => "!(ys.any Prod.snd)", "all" => "ys.all Prod.snd" }.fetch(op)
  puts <<~LEAN
    def test_#{op} (x : List (K × Bool)) := let ys := scan [] x; (#{expr}) = true
    theorem probe_#{op} (x y : List (K × Bool)) :
        (∀ z, test_#{op} (x ++ z) ↔ test_#{op} (y ++ z)) ↔
        ((test_#{op} x ↔ test_#{op} y) ∧
          ∀ k, test_#{op} (x ++ [(k,#{bit})]) ↔ test_#{op} (y ++ [(k,#{bit})])) := by
      simpa only [flipHit, test_#{op}, hit#{op.capitalize}] using probeHit #{bit} x y
    #print axioms probe_#{op}
  LEAN
end
