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

-- false triggers an OR suffix, true triggers an AND suffix.
def extend (trigger : Bool) (lhs rhs : Bool × List Nat) :=
  if lhs.1 == trigger then (rhs.1, lhs.2 ++ rhs.2) else lhs

theorem extendTree (env : Nat → Option Bool) (trigger : Bool) (x y : Expr)
    (p q : Bool × List Nat) (left : decideTree env x = some p)
    (right : decideTree env y = some q) :
    decideTree env (.gate trigger x y) = some (extend trigger p q) := by
  obtain ⟨l, xs⟩ := p
  obtain ⟨r, ys⟩ := q
  cases trigger <;> cases l <;> simp [decideTree, left, right, extend]

def hidden (a b : Bool × List Nat) := a.1 = b.1 ∧ a.2 ≠ b.2

theorem hiddenExact {α : Type} [DecidableEq α] (p q : Bool × List Nat) (id : Nat)
    (src dst : Option α) (s : State α) (trigger : Bool) :
    hidden (extend trigger (answer p id (observe src dst (save s)).1) q)
      (extend trigger (answer p id (observe src dst (save (save s))).1) q) ↔
      p.1 = false ∧ (observe src dst s).2 = true ∧ q.1 ≠ trigger ∧ q.2 ≠ [] := by
  simp only [transfer]
  obtain ⟨l, xs⟩ := p
  obtain ⟨r, ys⟩ := q
  cases trigger <;> cases l <;> cases r <;> cases (observe src dst s).2 <;>
    simp [hidden, extend, answer, List.append_assoc]

#print axioms extendTree
#print axioms hiddenExact
end Sigfactory.SavePredicate
