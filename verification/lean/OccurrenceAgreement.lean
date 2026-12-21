import HandlerMembership
import Super
namespace Sigfactory.OccurrenceAgreement
open HandlerMembership Lookup SuperLookup

-- Keep unknowns. An empty set of occurrences is not a certificate.
def agree [DecidableEq α] : List (Option α) → Option α
  | [] | none :: _ => none
  | some a :: xs => if xs.all (· == some a) then some a else none

theorem exact [DecidableEq α] (xs : List (Option α)) (v : α) :
    agree xs = some v ↔ xs ≠ [] ∧ ∀ x ∈ xs, x = some v := by
  cases xs with
  | nil => simp [agree]
  | cons x xs =>
    cases x with
    | none => simp [agree]
    | some a =>
      simp only [agree]
      split <;> simp_all [List.all_eq_true] <;> grind

def membership (xs : List Layer) (owner : Nat) :=
  agree ((xs.filter (fun p => p.1 == owner)).map (fun p => p.2.map listed))

theorem member (xs owner v) (ok : membership xs owner = some v)
    (row : Option Local) (hit : (owner, row) ∈ xs) :
    row.map listed = some v := by
  apply ((exact _ _).mp ok).2
  exact List.mem_map.mpr ⟨(owner,row), by simp [hit], rfl⟩

-- The caller supplies all possible current occurrences for this selector.
def nextBody (chain : List Slot) (current : Nat) (indices : List Nat) :=
  agree (indices.map fun i =>
    if chain[i]? = some (.body current) then target chain i else none)

theorem nextExact (chain current indices id) :
    nextBody chain current indices = some id ↔
      indices ≠ [] ∧ ∀ i ∈ indices, chain[i]? = some (.body current) ∧ target chain i = some id := by
  simp [nextBody, exact]

example : nextBody [.body 1, .body 2, .body 1, .body 3] 1 [0,2] = none := rfl
example : membership [(1, some .absent), (1, none)] 1 = none := rfl
example : membership [(1, some .absent), (1, some (.visibility true))] 1 = none := rfl
#print axioms member
#print axioms nextExact
end Sigfactory.OccurrenceAgreement
