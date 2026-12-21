import RescueSiblings
namespace Sigfactory.RescueReplay
open RescueSiblings RescueOrder

structure Row where
  id : Nat
  direct : Bool
  standard : Bool

inductive Verdict where
  | unconfirmed | rejected | candidate
  deriving DecidableEq

def decidePair : Option Row → Option Row → Verdict
  | some a, some b =>
    if a.id != b.id && a.direct && b.direct && a.standard && b.standard
    then .candidate else .rejected
  | _, _ => .unconfirmed

def replay : List (Option Row) → List Verdict
  | a :: b :: rest => decidePair a b :: replay (b :: rest)
  | _ => []

theorem count (xs : List (Option Row)) : (replay xs).length = xs.length - 1 := by
  induction xs with
  | nil => rfl
  | cons a xs ih =>
    cases xs with
    | nil => rfl
    | cons b rest => simp only [replay, List.length_cons, ih]; omega

theorem sound (a b : Row) (ok : decidePair (some a) (some b) = .candidate)
    (parent : Nat → Option Nat) (root : Nat)
    (links : ∀ r ∈ [a,b], r.direct = true → parent r.id = some root)
    (path : Nat → List Nat) (k : Nat) (chain : Chain parent (path k))
    (pre post : List Clause) (u v : Nat) :
    a.standard = true ∧ b.standard = true ∧
    first k (pre ++ clause path a.id u :: clause path b.id v :: post) =
    first k (pre ++ clause path b.id v :: clause path a.id u :: post) := by
  simp [decidePair, and_assoc] at ok
  obtain ⟨ne, da, db, sa, sb⟩ := ok
  exact ⟨sa, sb, preserve parent path k chain pre post a.id b.id u v ne
    ((links a (by simp) da).trans (links b (by simp) db).symm)⟩

#print axioms count
#print axioms sound
end Sigfactory.RescueReplay
