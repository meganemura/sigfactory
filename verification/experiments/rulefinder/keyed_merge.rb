# frozen_string_literal: true

require_relative "keyed_uniq"

def summary(xs)
  xs.uniq(&:first)
end

def combine(l, r, rule)
  a, b, order = rule
  left = l.select { |k, _| a[r.assoc(k) ? 1 : 0] == 1 }
  right = r.select { |k, _| b[l.assoc(k) ? 1 : 0] == 1 }
  order ? left + right : right + left
end

grammar = (0..3).to_a.product((0..3).to_a, [true, false])
parts = (0..2).flat_map { |n| [0, 1].product([true, false]).repeated_permutation(n).to_a }
fits = grammar.dup
weak = grammar.dup
parts.product(parts).each do |x, y|
  l, r, both = [x, y, x + y].map { summary(_1) }
  fits.select! { combine(l, r, _1) == both }
  weak.select! { combine(l, r, _1).map(&:last).tally == both.map(&:last).tally }
end
warn "#{parts.size**2} fits #{fits} counts #{weak}"
raise unless fits.one?
lmask, rmask, order = fits.first
held = [0, 1, 2].product([true, false]).repeated_permutation(6)
miss = 0
held.each do |xs|
  a, b, c = xs.each_slice(2).map { summary(_1) }
  expected = summary(xs)
  raise unless combine(combine(a, b, fits.first), c, fits.first) == expected
  raise unless combine(a, combine(b, c, fits.first), fits.first) == expected
  miss += 1 if (a + b + c).map(&:last).one? != expected.map(&:last).one?
end
warn "#{held.size} naive singleton errors #{miss}"

def keep(mask, x, y)
  ["[]", "#{x}.filter (fun p => decide (p.1 ∉ #{y}.map Prod.fst))",
   "#{x}.filter (fun p => decide (p.1 ∈ #{y}.map Prod.fst))", x][mask]
end

terms = [keep(lmask, "l", "r"), keep(rmask, "r", "l")]
terms.reverse! unless order
puts <<~LEAN
  def mergeKeys (l r : List (K × Bool)) := #{terms.join(" ++ ")}

  theorem restrictKeys (s u t : List K) (y : List (K × Bool))
      (h : ∀ a, a ∈ u ↔ a ∈ s ∨ a ∈ t) :
      scan u y = (scan t y).filter (fun p => decide (p.1 ∉ s)) := by
    induction y generalizing u t with
    | nil => simp [scan]
    | cons e y ih =>
      obtain ⟨k, b⟩ := e
      by_cases ht : k ∈ t
      · simp [scan, h, ht, ih u t h]
      · by_cases hs : k ∈ s
        · have he : ∀ a, a ∈ u ↔ a ∈ s ∨ a ∈ k :: t := by simp [h]; grind
          simp [scan, h, ht, hs, ih u _ he]
        · have he : ∀ a, a ∈ k :: u ↔ a ∈ s ∨ a ∈ k :: t := by simp [h]; grind
          simp [scan, h, ht, hs, ih _ _ he]

  theorem scan_join (s : List K) (x y : List (K × Bool)) :
      scan s (x ++ y) = scan s x ++
        (scan [] y).filter (fun p => decide (p.1 ∉ s ++ (scan s x).map Prod.fst)) := by
    induction x generalizing s with
    | nil => simpa [scan] using restrictKeys s s [] y (by simp)
    | cons e x ih =>
      obtain ⟨k, b⟩ := e
      by_cases hk : k ∈ s
      · simp [scan, hk, ih]
      · simp [scan, hk, ih]
        congr 2
        funext p
        grind

  theorem mergeExact (x y : List (K × Bool)) :
      mergeKeys (scan [] x) (scan [] y) = scan [] (x ++ y) := by
    rw [scan_join]
    simp [mergeKeys]
  #print axioms mergeExact
LEAN
