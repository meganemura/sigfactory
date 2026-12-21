import BooleanQuery
namespace Sigfactory.PredicateRecheck
open PredicateTree

-- none means that the dependency inventory is missing. Some [] is
-- reserved for independently justified constants.
abbrev Inventory := Nat → Option (List Nat)
abbrev Checks := Nat → Option Bool

def invalid (deps : Inventory) (checks : Checks) (i : Nat) : Bool :=
  match deps i with
  | none => true
  | some keys => keys.any fun k => checks k != some true

def replay (old : Nat → Option Bool) (tree : Expr) (deps : Inventory) (checks : Checks) :=
  decideTree (fun i => if invalid deps checks i then none else old i) tree

theorem available (deps : Inventory) (checks : Checks) (i : Nat) :
    invalid deps checks i = false ↔
      ∃ keys, deps i = some keys ∧ ∀ k ∈ keys, checks k = some true := by
  cases h : deps i <;> simp [invalid, h]

theorem exact (old tree b xs deps checks)
    (run : decideTree old tree = some (b, xs)) :
    (replay old tree deps checks).isSome = true ↔
      ∀ i ∈ xs, ∃ keys, deps i = some keys ∧ ∀ k ∈ keys, checks k = some true := by
  simp only [replay, eraseExact old tree b xs run, available]

-- The caller must justify that the dependency list covers each decision.
theorem sound (old new : Nat → Option Bool) (tree b xs) (deps : Inventory) (checks : Checks)
    (run : decideTree old tree = some (b, xs))
    (covers : ∀ i keys, deps i = some keys → (∀ k ∈ keys, checks k = some true) →
      new i = old i)
    (ok : (replay old tree deps checks).isSome = true) :
    decideTree new tree = some (b, xs) := by
  apply reuse old new tree b xs run
  intro i hi
  obtain ⟨keys, h, passed⟩ := (exact old tree b xs deps checks run).mp ok i hi
  exact covers i keys h passed

-- A rule supplies required keys independently of the recorded inventory.
def audit (required recorded : Inventory) : Inventory := fun i =>
  match required i, recorded i with
  | some need, some haveKeys =>
    if need.all (fun k => haveKeys.contains k) then some haveKeys else none
  | _, _ => none

theorem audited (old tree b xs required recorded checks)
    (run : decideTree old tree = some (b, xs))
    (ok : (replay old tree (audit required recorded) checks).isSome = true) :
    (replay old tree required checks).isSome = true := by
  apply (exact old tree b xs required checks run).mpr
  intro i hi
  obtain ⟨keys, h, passed⟩ := (exact _ _ _ _ _ _ run).mp ok i hi
  cases hr : required i with
  | none => simp [audit, hr] at h
  | some need =>
    cases hs : recorded i with
    | none => simp [audit, hs] at h
    | some actual =>
      simp [audit, hr, hs] at h
      obtain ⟨included, rfl⟩ := h
      exact ⟨need, rfl, fun k hk => passed k (included k hk)⟩

#print axioms exact
#print axioms sound
#print axioms audited
end Sigfactory.PredicateRecheck
