import SaveBoundary

namespace Sigfactory.PostSaveReader
open SaveBoundary

-- Effective cache after stale-target checks. Some none is cached nil.
-- visible includes scope, connection and read-snapshot visibility.
structure Read where
  key : Option Nat
  cache : Option (Option Nat)
  visible : Nat → Bool

def get (r : Read) : Option Nat :=
  match r.cache with
  | some hit => hit
  | none => r.key.filter r.visible

theorem exact (r : Read) :
    (get r).isSome = true ↔
    (∃ id, r.cache = some (some id)) ∨
    (r.cache = none ∧ ∃ id, r.key = some id ∧ r.visible id = true) := by
  rcases r with ⟨key, cache, visible⟩
  cases cache with
  | some hit => cases hit <;> simp [get]
  | none =>
    cases key with
    | none => simp [get]
    | some id => cases h : visible id <;> simp [get, Option.filter, h]

-- An enforced non-null FK constrains the stored row, not the live object.
theorem fresh (s : State (Option Nat)) (r : Read) (existsRow : Nat → Prop)
    (db : ∃ id, (save s).stored = some id ∧ existsRow id)
    (same : r.key = (save s).current)
    (unloaded : r.cache = none)
    (scope : ∀ id, existsRow id → r.visible id = true) :
    get r = r.key ∧ (get r).isSome = true := by
  obtain ⟨id, stored, row⟩ := db
  have key : r.key = some id := same.trans stored
  simp [get, unloaded, key, Option.filter, scope id row]

example : get ⟨some 1, some none, fun _ => true⟩ = none := rfl
example : get ⟨some 1, none, fun _ => false⟩ = none := rfl
example : get ⟨some 1, some (some 1), fun _ => false⟩ = some 1 := rfl
#print axioms exact
#print axioms fresh
end Sigfactory.PostSaveReader
