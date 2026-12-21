import Outbox

namespace Sigfactory.ResultContext

-- Frames from a completed expression to the nearest method or block boundary.
-- A branch frame describes the arm that was taken, never its condition.
inductive Frame where
  | tail | branch | followed | explicit
  deriving DecidableEq

inductive Exit (α : Type) where
  | normal (value : α)
  | returned (value : α)

def value : Exit α → α
  | .normal a | .returned a => a

-- The suffix may itself return early. Its completion must be independent
-- of the discarded expression value when the incoming states agree.
def run (suffix : Nat → Exit α) (i : Nat) (x : Exit α) : List Frame → Exit α
  | [] => x
  | f :: fs =>
    match x with
    | .returned _ => x
    | .normal a =>
      match f with
      | .tail | .branch => run suffix (i+1) x fs
      | .followed => run suffix (i+1) (suffix i) fs
      | .explicit => .returned a

def carries : List Frame → Bool
  | [] => true
  | .tail :: fs | .branch :: fs => carries fs
  | .explicit :: _ => true
  | .followed :: _ => false

theorem transport (suffix : Nat → Exit α) (fs : List Frame) (i : Nat) (a b : α) :
    value (run suffix i (.normal a) fs) = value (run suffix i (.normal b) fs) ↔
      carries fs = false ∨ a = b := by
  induction fs generalizing i with
  | nil => simp [run, value, carries]
  | cons f fs ih =>
    cases f <;> simp [run, carries, ih] <;> rfl

#print axioms transport

open Sigfactory.Outbox

-- The reader observes the first ID. Both versions reach the same frame path.
theorem firstAtBoundary (suffix : Nat → Exit (Option Nat)) (fs : List Frame)
    (rows left right : List Entry) (valid : admissible rows)
    (bounds : ∀ x ∈ left, inRange x)
    (same : (left.foldl accept rows).Perm (right.foldl accept rows)) :
    (∀ a b : List Nat, a.Perm ((winners rows left).map Entry.id) →
      b.Perm ((winners rows right).map Entry.id) →
      value (run suffix 0 (.normal a.head?) fs) =
      value (run suffix 0 (.normal b.head?) fs)) ↔
      carries fs = false ∨ (winners rows left).length ≤ 1 := by
  cases h : carries fs with
  | false => simp [transport, h]
  | true =>
    simp only [transport, h, Bool.true_eq_false, false_or]
    exact firstAcross rows left right valid bounds same

#print axioms firstAtBoundary
end Sigfactory.ResultContext
