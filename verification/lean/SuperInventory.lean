import Super
import PrefixInventory

namespace Sigfactory.SuperInventory
open Lookup PartialLookup SuperLookup PrefixInventory

-- The same ordered definitions occur on both sides of an inserted
-- segment. This includes a segment between a caller and its super.
theorem insert (calls : Nat → Bool) (rows : List Row) (extra : List Slot)
    (fit : Fits (rows.map observe) extra) (ok : rows.all absent = true)
    (before after : List Slot) :
    path calls (before ++ extra ++ after) = path calls (before ++ after) := by
  induction before with
  | nil =>
    simp only [List.nil_append]
    induction rows generalizing extra with
    | nil => cases fit; rfl
    | cons r rs ih =>
      obtain ⟨a,b⟩ := Bool.and_eq_true_iff.mp ok
      rw [List.map_cons, show observe r = some .miss by simp [observe,a]] at fit
      cases fit with
      | known _ tail => rw [List.cons_append, path]; apply ih _ tail b
  | cons slot rest ih =>
    cases slot with
    | blocked => rfl
    | miss => exact ih
    | body id => simp only [List.cons_append, path, ih]

-- A projection of lookup dependencies, not behavior equivalence.
def agree (calls : Nat → Bool) (old fresh : List Slot) :=
  (path calls old).isSome && path calls old == path calls fresh

theorem exact (calls old fresh) :
    agree calls old fresh = true ↔
    ∃ ids, path calls old = some ids ∧ path calls fresh = some ids := by
  cases a : path calls old <;> cases b : path calls fresh <;>
    simp [agree, a, b] <;> exact eq_comm

#print axioms insert
#print axioms exact
end Sigfactory.SuperInventory
