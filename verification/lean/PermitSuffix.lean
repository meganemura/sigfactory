import PermitTransfer

namespace Sigfactory.PermitSuffix
open PermitTransfer StrongParameters

abbrev Name := List Nat

def digit (n : Nat) := decide (48 ≤ n ∧ n ≤ 57)

def endings : List Name := [[41], [105,41], [102,41]]

def suffix (base key : Name) : Bool :=
  (List.range (key.length + 1)).any fun i =>
    let ds := (key.drop (base.length + 1)).take i
    decide (ds ≠ []) && ds.all digit && endings.any fun tail =>
      key == base ++ [40] ++ ds ++ tail

theorem exact (base key : Name) :
    suffix base key = true ↔ ∃ ds : Name, ds ≠ [] ∧ ds.all digit = true ∧
      ∃ tail ∈ endings, key = base ++ [40] ++ ds ++ tail := by
  simp only [suffix, List.any_eq_true, List.mem_range, Bool.and_eq_true,
    decide_eq_true_eq, beq_iff_eq]
  constructor
  · rintro ⟨i, _, ⟨ne, good⟩, rest⟩
    exact ⟨_, ne, good, rest⟩
  · rintro ⟨ds, ne, good, tail, ht, rfl⟩
    refine ⟨ds.length, by simp; omega, ?_⟩
    have drop : ((base ++ [40] ++ ds ++ tail).drop (base.length + 1)).take ds.length = ds := by
      simp [List.append_assoc, List.drop_append, List.drop_eq_nil_of_le (Nat.le_succ base.length)]
    rw [drop]
    exact ⟨⟨ne, good⟩, tail, ht, rfl⟩

def parent (names : Nat → Name) (filters : List Nat) (k : Nat) :=
  filters.find? fun p => suffix (names p) (names k)

theorem selected (names filters kind token k) :
    (permit filters (parent names filters) kind token).fields k = some (token k) ↔
      (k ∈ filters ∨ ∃ p ∈ filters, suffix (names p) (names k) = true) ∧
      permittedScalar (kind k) = true := by
  rw [retained]
  simp only [parent]
  let test := fun p => suffix (names p) (names k)
  have aux : (∃ p, filters.find? test = some p ∧ p ∈ filters) ↔
      ∃ p ∈ filters, test p = true := by
    constructor
    · rintro ⟨p, h, hp⟩
      exact ⟨p, hp, List.find?_some h⟩
    · rintro ⟨p, hp, ok⟩
      cases eq : filters.find? test with
      | some q => exact ⟨q, rfl, List.mem_of_find?_eq_some eq⟩
      | none => simp [List.find?_eq_none] at eq; simp [eq p hp] at ok
  rw [aux]

#print axioms exact
#print axioms selected
end Sigfactory.PermitSuffix
