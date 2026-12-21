import Columns

namespace StringifyDelta
open Columns

abbrev Text := Option String

def stringify (x : Text) : Text := some (x.getD "")

theorem caller {α : Type} (observe : Text → α) (x : Text) :
    observe (stringify x) ≠ observe x ↔
      x = none ∧ observe (some "") ≠ observe none := by
  cases x <;> simp [stringify]

theorem loaded {α : Type} (observe : Text → α) (d : Decl) (kind : d.kind = .string)
    (rows : List Row) (key : Option Nat) (row : Row)
    (found : select rows key = some row)
    (valid : ∀ r ∈ rows, conforms (compile d) r.value) :
    ∃ x, Columns.read row.value = some x ∧
      (observe (stringify x) ≠ observe x ↔
        row.value = .null ∧ d.nullArg ≠ some false ∧ observe (some "") ≠ observe none) := by
  have ok := valid row (selected found).1
  obtain ⟨x, hx⟩ := reader kind ok
  refine ⟨x, hx, ?_⟩
  rw [caller]
  have h := (schema d row.value).mpr ok
  cases hc : row.value <;> simp_all [Columns.read, Columns.accepts] <;> grind

theorem uniform {α : Type} (observe : Text → α) (flag : Option Bool) :
    (∀ c x, conforms (compile ⟨.string, flag⟩) c → Columns.read c = some x →
      observe (stringify x) = observe x) ↔
    flag = some false ∨ observe (some "") = observe none := by
  constructor
  · intro h
    by_cases f : flag = some false
    · exact Or.inl f
    exact Or.inr (h .null none ((schema _ _).mp f) rfl)
  · intro h c x ok hx
    have valid := (schema _ _).mpr ok
    cases c <;> simp_all [Columns.read, Columns.accepts, stringify] <;> grind [stringify]

theorem fallback (x : Text) : stringify x = x.orElse (fun _ => some "") := by
  cases x <;> rfl

#print axioms loaded
#print axioms uniform
#print axioms fallback
end StringifyDelta
