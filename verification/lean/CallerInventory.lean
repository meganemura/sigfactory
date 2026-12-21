import MixinFootprint

namespace Sigfactory.CallerInventory
open SelectorBound MixinFootprint

-- File ordinal and byte offset within a fixed source manifest.
abbrev Site := Nat × Nat
abbrev Evidence := Site × Option Path

def audit (tokens : List Site) (rows : List Evidence) : Bool :=
  decide tokens.Nodup && tokens == rows.map Prod.fst && rows.all (fun r => r.2.isSome)

def paths (rows : List Evidence) := rows.filterMap Prod.snd

theorem represented (tokens rows) (ok : audit tokens rows = true)
    (s : Site) (seen : s ∈ tokens) :
    ∃ p ∈ paths rows, (s, some p) ∈ rows := by
  simp only [audit, Bool.and_eq_true_iff, beq_iff_eq, List.all_eq_true] at ok
  rw [ok.1.2] at seen
  obtain ⟨⟨k,v⟩, mem, eq⟩ := List.mem_map.mp seen
  have known := ok.2 _ mem
  cases v with
  | none => contradiction
  | some p =>
    change k = s at eq
    subst k
    exact ⟨p, List.mem_filterMap.mpr ⟨_, mem, rfl⟩, mem⟩

-- Token coverage and site-to-path interpretation remain external, as do
-- the lookup and effect table fidelity assumptions of the dispatch model.
theorem noOmittedHit {α : Type} (tokens rows pin effects targets)
    (ok : audit tokens rows = true)
    (valid : checked pin (paths rows) effects targets = true)
    (site : α → Site) (name : α → String)
    (visible : ∀ a, site a ∈ tokens)
    (faithful : ∀ a p, (site a, some p) ∈ rows → possible pin p (name a)) :
    ∀ a, ¬ DispatchEffects.Reaches effects (name a) := by
  intro a
  obtain ⟨p, mem, row⟩ := represented _ _ ok _ (visible a)
  simpa using (selected _ _ _ _ [] valid (by simp [separate]) p mem _ (faithful a p row)).1

#print axioms noOmittedHit
end Sigfactory.CallerInventory
