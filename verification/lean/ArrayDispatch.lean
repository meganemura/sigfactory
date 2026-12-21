import NonemptyProducer
import PartialLookup
namespace Sigfactory.ArrayDispatch
open Lookup PartialLookup NonemptyProducer EachWrapper RaiseBoundary ControllerRenders

-- IDs 0..3 denote reviewed empty?, each, last and element == respectively.
abbrev Path := List (Option Slot)
def check (empty each last equal : Path) :=
  winner empty == some 0 && winner each == some 1 &&
  winner last == some 2 && winner equal == some 3

def proves (path : Path) (id : Nat) :=
  ∀ chain, Fits path chain → resolve chain = some id

theorem exact (p q r t : Path) :
    check p q r t = true ↔
    proves p 0 ∧ proves q 1 ∧ proves r 2 ∧ proves t 3 := by
  simp [check, proves, exactWinner, and_assoc]

theorem guarded {K : Type} (eq : K → K → Bool) (attempt : K → Option Value)
    (xs ys now : List K) (p q r t : Path) (ok : check p q r t = true)
    (producer : proves p 0 → produce xs = some ys)
    (stable : proves q 1 → proves r 2 → now.getLast? = ys.getLast?)
    (comparison : proves t 3 → ∀ k, ys.getLast? = some k →
      attempt k = none → eq k k = true) (a b : Exit) :
    wrap a (loop (trace eq attempt now)) = wrap b (loop (trace eq attempt now)) := by
  obtain ⟨ep, it, la, cmp⟩ := (exact p q r t).mp ok
  exact reuse eq attempt xs ys now (producer ep) (stable it la) (comparison cmp) a b

#print axioms exact
#print axioms guarded
end Sigfactory.ArrayDispatch
