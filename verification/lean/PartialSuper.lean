import LookupPair
import Super

namespace Sigfactory.PartialSuper
open Lookup PartialLookup SuperLookup
open LookupPair (Path)

def pessimistic (xs : Path) := xs.map (fun s => s.getD .blocked)

theorem fits (xs : Path) : Fits xs (pessimistic xs) := by
  induction xs with
  | nil => exact .nil
  | cons s xs ih =>
    cases s with
    | none => exact .hole .blocked ih
    | some v => exact .known v ih

variable (calls : Nat → Bool)

theorem pathExact (xs : Path) (ids : List Nat) :
    path calls (pessimistic xs) = some ids ↔
      ∀ ys, Fits xs ys → path calls ys = some ids := by
  constructor
  · intro h ys fit
    induction fit generalizing ids with
    | nil => exact h
    | hole => contradiction
    | known s _ ih =>
      cases s with
      | blocked => contradiction
      | miss => exact ih _ h
      | body n =>
        cases c : calls n with
        | false => simpa [pessimistic, path, c] using h
        | true =>
          change (if calls n then _ else _) = _ at h
          simp only [c, ite_true, Option.map_eq_some_iff] at h
          obtain ⟨tail, hit, rfl⟩ := h
          simp [path, c, ih _ hit]
  · exact fun h => h _ (fits xs)

def check (a b : Path) :=
  ReceiverTransfer.reuse (path calls (pessimistic a)) (path calls (pessimistic b))

theorem checkExact (a b : Path) :
    check calls a b = true ↔ ∃ ids,
      (∀ x, Fits a x → path calls x = some ids) ∧
      (∀ y, Fits b y → path calls y = some ids) := by
  simp only [← pathExact, check, ReceiverTransfer.reuse]
  cases path calls (pessimistic a) <;> cases path calls (pessimistic b) <;> simp
  exact eq_comm

#print axioms checkExact
end Sigfactory.PartialSuper
