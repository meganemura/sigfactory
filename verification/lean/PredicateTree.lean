import CallerDecision
namespace Sigfactory.PredicateTree
open ControllerRenders

-- The flag is the left truthiness that triggers the right side.
inductive Expr where
  | leaf (id : Nat)
  | gate (whenRight : Bool) (lhs rhs : Expr)

def eval (env : Nat → Option Value) : Expr → Option (Value × List Nat)
  | .leaf i => (env i).map fun v => (v, [i])
  | .gate b x y => do
    let (v, xs) ← eval env x
    if truthy v == b then
      let (w, ys) ← eval env y
      return (w, xs ++ ys)
    else return (v, xs)

def project (p : Value × List Nat) := (truthy p.1, p.2)

def decideTree (env : Nat → Option Bool) : Expr → Option (Bool × List Nat)
  | .leaf i => (env i).map fun v => (v, [i])
  | .gate b x y => do
    let (v, xs) ← decideTree env x
    if v == b then
      let (w, ys) ← decideTree env y
      return (w, xs ++ ys)
    else return (v, xs)

theorem correct (env : Nat → Option Value) (e : Expr) :
    decideTree (fun i => (env i).map truthy) e = (eval env e).map project := by
  induction e with
  | leaf i => cases h : env i <;> simp [eval, decideTree, project, h]
  | gate b x y hx hy =>
    cases a : eval env x with
    | none => simp [eval, decideTree, hx, a]
    | some p =>
      obtain ⟨v,xs⟩ := p
      cases c : eval env y <;> by_cases h : truthy v = b <;>
        simp [eval, decideTree, hx, hy, project, a, c, h]

#print axioms correct
end Sigfactory.PredicateTree
