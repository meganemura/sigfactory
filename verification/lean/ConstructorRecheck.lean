import ConstructorRegion

namespace Sigfactory.ConstructorRecheck
open DispatchEffects

-- Names are resolved identities. Compare the properties needed by this
-- certificate, allowing harmless edge changes inside the same region.
def validAt (region : List String) (rows : List Row) (n : String) :=
  rows.any (fun r => r.name == n) &&
  rows.all (fun r => r.name != n || (!r.hazard && r.calls.all (region.contains ·)))

def check (region dirty : List String) (now : List Row) :=
  (region.filter dirty.contains).all (validAt region now)

theorem exact (region dirty old now)
    (was : closed old region = true)
    (coverage : ∀ n ∈ region, n ∉ dirty → validAt region now n = validAt region old n) :
    check region dirty now = true ↔ closed now region = true := by
  change region.all (validAt region old) = true at was
  change _ ↔ region.all (validAt region now) = true
  simp only [check, List.all_eq_true, List.mem_filter, List.contains_iff_mem] at *
  constructor
  · intro h n inside
    by_cases edited : n ∈ dirty
    · exact h n ⟨inside, edited⟩
    · rw [coverage n inside edited]
      exact was n inside
  · exact fun h n mem => h n mem.1

theorem reuse (region dirty old now root)
    (was : closed old region = true)
    (coverage : ∀ n ∈ region, n ∉ dirty → validAt region now n = validAt region old n)
    (ok : check region dirty now = true) (inside : root ∈ region) :
    ¬ Reaches now root :=
  fun bad => excludes now region ((exact region dirty old now was coverage).mp ok) root bad inside

theorem byRows (region dirty old now root)
    (was : closed old region = true)
    (coverage : ∀ n ∈ region, n ∉ dirty → ∀ r : Row, r.name = n → (r ∈ old ↔ r ∈ now))
    (ok : check region dirty now = true) (inside : root ∈ region) :
    ¬ Reaches now root := by
  intro bad
  refine excludes now region ?_ root bad inside
  change region.all (validAt region now) = true
  simp only [List.all_eq_true]
  intro n mem
  by_cases h : n ∈ dirty
  · exact List.all_eq_true.mp ok n (List.mem_filter.mpr ⟨mem, by simpa using h⟩)
  simp [closed] at was
  obtain ⟨⟨r, seen, name⟩, clean⟩ := was n mem
  simp [validAt]
  refine ⟨⟨r, (coverage n mem h r name).mp seen, name⟩, ?_⟩
  intro s fresh
  by_cases eq : s.name = n
  · exact clean s ((coverage n mem h s eq).mpr fresh)
  · exact .inl eq

#print axioms byRows
end Sigfactory.ConstructorRecheck
