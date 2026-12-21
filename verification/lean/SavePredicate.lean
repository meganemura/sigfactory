import PredicateTree
import SaveBoundary

namespace Sigfactory.SavePredicate
open PredicateTree SaveBoundary

-- The last leaf is a fresh occurrence of a dirty predicate. Even if
-- the same Ruby selector occurred earlier, its occurrence id differs.
def answer (prefixResult : Bool × List Nat) (id : Nat) (flag : Bool) :=
  if prefixResult.1 then prefixResult else (flag, prefixResult.2 ++ [id])

theorem appendTest (env : Nat → Option Bool) (prefixTree : Expr) (p : Bool × List Nat)
    (id : Nat) (flag : Bool) (prior : decideTree env prefixTree = some p)
    (known : env id = some flag) :
    decideTree env (.gate false prefixTree (.leaf id)) = some (answer p id flag) := by
  obtain ⟨v, xs⟩ := p
  cases v <;> simp [decideTree, prior, known, answer]

theorem reached (p : Bool × List Nat) (id : Nat) (flag : Bool) (fresh : id ∉ p.2) :
    id ∈ (answer p id flag).2 ↔ p.1 = false := by
  cases p with
  | mk v xs => cases v <;> simp_all [answer]

theorem savedDiff {α : Type} [DecidableEq α] (p : Bool × List Nat) (id : Nat)
    (src dst : Option α) (s : State α) :
    answer p id (observe src dst (save s)).1 ≠
      answer p id (observe src dst (save (save s))).1 ↔
      p.1 = false ∧ (observe src dst s).2 = true := by
  simp only [transfer]
  obtain ⟨v, xs⟩ := p
  cases v <;> cases (observe src dst s).2 <;> simp [answer]

#print axioms appendTest
#print axioms reached
#print axioms savedDiff
end Sigfactory.SavePredicate
