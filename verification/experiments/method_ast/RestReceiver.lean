import StringifyCaller

namespace RestReceiver

-- A single plain block parameter binds one yielded value. Frames are
-- ordered from the innermost block outwards.
def receiver {α : Type} (frames : List α) (depth : Nat) (other : List α) : Option α :=
  (frames[depth]?).bind fun arg => (arg :: other)[0]?

theorem capture {α : Type} (inner outer other : List α) (item : α) :
    receiver (inner ++ item :: outer) inner.length other = some item := by
  induction inner with
  | nil => rfl
  | cons a xs ih => simp [receiver] at ih ⊢

theorem propagate {α : Type} (items : List α) (i : Nat) (item : α)
    (yielded : items[i]? = some item) (inner outer other : List α)
    (P : α → Prop) (allItems : ∀ x ∈ items, P x) :
    ∃ x, receiver (inner ++ item :: outer) inner.length other = some x ∧ P x :=
  ⟨item, capture inner outer other item, allItems item (List.mem_of_getElem? yielded)⟩

-- Selecting the inner frame instead can produce a different receiver.
example : receiver [0, 1] 0 [] ≠ receiver [0, 1] 1 [] := by decide
#print axioms propagate
end RestReceiver
