# frozen_string_literal: true

# Each site can emit any value in its nonempty alternative set.
values = [nil, false, 0, :tea]
sites = (1..4).flat_map { |n| values.combination(n).to_a }

def observations(sites, lengths)
  lengths.flat_map do |n|
    sites.repeated_permutation(n).map do |ss|
      paths = ss.empty? ? [[]] : ss.first.product(*ss.drop(1))
      lists = paths.map { |xs| xs.filter_map(&:itself) }
      counts = [ss.count(&:all?), ss.count(&:any?), n]
      hits = (-n-1..n+1).map do |i|
        flags = lists.map { |xs| xs.fetch(i, :missing) != :missing }
        [i, flags.all?, flags.any?]
      end
      [counts, hits]
    end
  end
end

def estimate(expr, counts)
  expr.last + counts.zip(expr).sum { |x, coeff| x * coeff }
end

train = observations(sites, 0..2)
forms = (-2..2).to_a.repeated_permutation(4).to_a
fits = [1, 2].map do |mode|
  forms.select do |expr|
    train.all? do |counts, hits|
      size = estimate(expr, counts)
      size >= 0 && hits.all? { |row| (-size...size).cover?(row.first) == row[mode] }
    end
  end
end
raise unless fits.all?(&:one?)
warn "#{train.length} training panels, forms=#{fits.inspect}"
stats = Hash.new(0)
observations(sites, [3]).each do |counts, hits|
  lo, hi = fits.map { |exprs| estimate(exprs.first, counts) }
  hits.each do |i, always, ever|
    raise unless (-lo...lo).cover?(i) == always && (-hi...hi).cover?(i) == ever
    stats[always ? :never_default : ever ? :either : :always_default] += 1
    stats[:raw_errors] += 1 if (-3...3).cover?(i) && !always
  end
end
warn stats.inspect

def render(expr)
  %w[lower upper List.length].zip(expr).map { |f, c| "(#{c} : Int) * (#{f} ss : Int)" }.join(" + ") + " + (#{expr.last})"
end
%w[FilterModel.txt NullableModel.txt].each { |f| puts File.read(File.join(__dir__, f)) }
puts DATA.read
puts <<~LEAN
  theorem inferred_bounds (ss : List (Site V)) (i : Int) :
      ((∀ xs, runs ss xs → slot (xs.filterMap truth) i ≠ none) ↔
        inBounds (#{render(fits.first.first)}) i) ∧
      ((∃ xs, runs ss xs ∧ slot (xs.filterMap truth) i ≠ none) ↔
        inBounds (#{render(fits.last.first)}) i) := by
    simp only [Int.zero_mul, Int.one_mul, Int.add_zero, Int.zero_add]
    obtain ⟨bound, ⟨lo, hlo, elo⟩, ⟨hi, hhi, ehi⟩⟩ := extremes ss
    simp only [slot_hit, inBounds]
    constructor
    · constructor
      · intro h
        have := h lo hlo
        omega
      · intro h xs hx
        have := bound xs hx
        omega
    · constructor
      · rintro ⟨xs, hx, h⟩
        have := bound xs hx
        omega
      · intro h
        exact ⟨hi, hhi, by omega⟩

  #print axioms inferred_bounds
LEAN
__END__
open Classical
abbrev Site (V : Type) := { s : List (Value V) // s ≠ [] }
variable {V : Type}

def runs : List (Site V) → List (Value V) → Prop
  | [], ys => ys = []
  | s :: ss, ys => ∃ x ∈ s.val, ∃ tail, runs ss tail ∧ ys = x :: tail

noncomputable def lower : List (Site V) → Nat
  | [] => 0
  | s :: ss => lower ss + if ∃ x ∈ s.val, truth x = none then 0 else 1

noncomputable def upper : List (Site V) → Nat
  | [] => 0
  | s :: ss => upper ss + if ∃ x ∈ s.val, truth x ≠ none then 1 else 0

theorem extremes (ss : List (Site V)) :
    (∀ xs, runs ss xs → lower ss ≤ (xs.filterMap truth).length ∧
      (xs.filterMap truth).length ≤ upper ss) ∧
    (∃ xs, runs ss xs ∧ (xs.filterMap truth).length = lower ss) ∧
    (∃ xs, runs ss xs ∧ (xs.filterMap truth).length = upper ss) := by
  induction ss with
  | nil => simp [runs, lower, upper]
  | cons s ss ih =>
    obtain ⟨bounds, ⟨lo, hlo, elo⟩, ⟨hi, hhi, ehi⟩⟩ := ih
    obtain ⟨x, hx⟩ := List.exists_mem_of_ne_nil s.val s.property
    refine ⟨?_, ?_, ?_⟩
    · rintro xs ⟨y, hy, tail, ht, rfl⟩
      have := bounds tail ht
      rw [lower, upper, List.filterMap_cons]
      cases e : truth y with
      | none =>
        rw [ite_eq_left (show ∃ z ∈ s.val, truth z = none from ⟨y, hy, e⟩)]
        simp only
        split <;> omega
      | some v =>
        rw [ite_eq_left (show ∃ z ∈ s.val, truth z ≠ none from ⟨y, hy, by simp [e]⟩)]
        simp only [List.length_cons]
        split <;> omega
    · rw [lower]
      split
      · rename_i h
        obtain ⟨y, hy, e⟩ := h
        exact ⟨y :: lo, ⟨y, hy, lo, hlo, rfl⟩, by simp [e, elo]⟩
      · rename_i h
        refine ⟨x :: lo, ⟨x, hx, lo, hlo, rfl⟩, ?_⟩
        cases e : truth x with
        | none => exact False.elim (h ⟨x, hx, e⟩)
        | some v => simp [e, elo]
    · rw [upper]
      split
      · rename_i h
        obtain ⟨y, hy, e⟩ := h
        refine ⟨y :: hi, ⟨y, hy, hi, hhi, rfl⟩, ?_⟩
        cases eq : truth y <;> simp_all
      · rename_i h
        have e : truth x = none := Classical.byContradiction (fun ne => h ⟨x, hx, ne⟩)
        exact ⟨x :: hi, ⟨x, hx, hi, hhi, rfl⟩, by simp [e, ehi]⟩

def inBounds (n i : Int) := -n ≤ i ∧ i < n

theorem slot_hit (xs : List (Value V)) (i : Int) :
    slot xs i ≠ none ↔ inBounds xs.length i := by
  unfold inBounds
  rcases slot_spec xs i with ⟨h, out⟩ | ⟨lo, hi, x, _, h⟩
  · simp [h]; omega
  · simp [h, lo, hi]
