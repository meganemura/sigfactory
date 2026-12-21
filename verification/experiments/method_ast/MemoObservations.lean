import MemoMutation

namespace MemoObservations
open MemoIdentity MemoMutation

inductive Event where
  | store (w : Write)
  | load (site : Nat) (ref : Read)

abbrev Row := Nat × Nat × Nat

-- Reference semantics, executing both heaps in lockstep.
def replay (a b : Heap) : List Event → List Row
  | [] => []
  | .store w :: es => replay (execute Read.before a [w]) (execute Read.afterEdit b [w]) es
  | .load i x :: es => (i, a x.before, b x.afterEdit) :: replay a b es

def value (s : Side) (h : Heap) (ws : List Write) (x : Read) :=
  (latest s x ws).getD (h (s x))

-- Scan only prior writes in newest-first order at each observed load.
def report (a b : Heap) (ws : List Write) : List Event → List Row
  | [] => []
  | .store w :: es => report a b (w :: ws) es
  | .load i x :: es =>
    let l := value Read.before a ws x
    let r := value Read.afterEdit b ws x
    if l = r then report a b ws es else (i,l,r) :: report a b ws es

theorem correct (a b : Heap) (es : List Event) (ws : List Write)
    (l r : Heap)
    (left : ∀ x : Read, l x.before = value Read.before a ws x)
    (right : ∀ x : Read, r x.afterEdit = value Read.afterEdit b ws x) :
    report a b ws es = (replay l r es).filter (fun row => row.2.1 != row.2.2) := by
  induction es generalizing ws l r with
  | nil => rfl
  | cons e es ih =>
    cases e with
    | store w =>
      rcases w with ⟨x,n⟩
      apply ih
      · intro y
        simp [execute, left, value, latest]
        split <;> rfl
      · intro y
        simp [execute, right, value, latest]
        split <;> rfl
    | load i x =>
      by_cases h : value Read.before a ws x = value Read.afterEdit b ws x <;>
        simp [report, replay, ih ws l r left right, left, right, h]

theorem exact (a b : Heap) (es : List Event) :
    report a b [] es = (replay a b es).filter (fun row => row.2.1 != row.2.2) :=
  correct a b es [] a b (fun _ => rfl) (fun _ => rfl)

#print axioms exact
end MemoObservations
