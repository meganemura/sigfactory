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

namespace Sigfactory.CallerInventory
open SendLookup Lookup PartialLookup

-- This only follows the immediate forwarding chain, not ordinary callees.
def forwards (s : String) := s == "send" || s == "__send__"

-- Each hop records a selector literal, the expected forwarding primitive
-- and its lookup snapshot. No path through a wrapper licenses exclusion.
structure Hop where
  literal : Option String
  pin : Nat
  lookup : Snapshot

def reachesPublic : List Hop → Option Bool
  | [] => none
  | h :: hs => do
    let name ← h.literal
    if classify h.pin h.lookup != .primitive then none
    else if forwards name then reachesPublic hs
    else some (name == "public_send")

-- Concrete dispatch observations stop at the first non-forwarded name.
inductive Dispatch : List Hop → Bool → Prop where
  | opaque (result : Bool) : Dispatch [] result
  | step (h : Hop) (hs : List Hop) (ys : List Slot) (name : String) (result : Bool)
      (fit : Fits h.lookup ys)
      (literal : h.literal = none ∨ h.literal = some name)
      (primitive : resolve ys = some h.pin →
        forwards name = true → Dispatch hs result)
      (stop : resolve ys = some h.pin → forwards name = false → result = (name == "public_send")) :
      Dispatch (h :: hs) result

theorem dispatchExact (xs : List Hop) (result answer : Bool)
    (run : Dispatch xs result) (known : reachesPublic xs = some answer) :
    result = answer := by
  induction xs with
  | nil => contradiction
  | cons h hs ih =>
    cases run with
    | step _ _ ys name _ fit literal primitive stop =>
      rcases literal with absent | present
      · simp [reachesPublic, absent] at known
      cases route : classify h.pin h.lookup with
      | unknown => simp [reachesPublic, present, route] at known
      | primitive =>
        have hit := (precise _ _).mp route ys fit
        cases f : forwards name <;> simp [reachesPublic, present, route, f] at known
        · exact (stop hit f).trans known
        · exact ih (primitive hit f) known

#print axioms dispatchExact
end Sigfactory.CallerInventory
