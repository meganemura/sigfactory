import PredicateReuse
namespace Sigfactory.PredicateOperand
open ControllerRenders Lookup SuperResult PredicateTree

inductive Evidence where
  | unknown
  | field (value : Value)
  | send (body : Nat → Body) (env : Env) (slots : List Slot)
  | builtinNot (receiver : Evidence)

-- Only truthiness is observed. Other 0 represents true here.
def value : Evidence → Option Value
  | .unknown => none
  | .field v => some v
  | .send body env slots => (run body env slots).map Prod.fst
  | .builtinNot e => (value e).map fun v => if truthy v then .false_ else .other 0

def branch : Evidence → Option Bool
  | .unknown => none
  | .field v => some (truthy v)
  | .send body env slots => CallerDecision.decision body env slots
  | .builtinNot e => (branch e).map Bool.not

theorem projects (e : Evidence) : branch e = (value e).map truthy := by
  induction e with
  | unknown | field => rfl
  | send body env slots =>
    simp [branch, value, CallerDecision.projects, Function.comp_def]
  | builtinNot e ih =>
    cases h : value e with
    | none => simp [branch, value, ih, h]
    | some v => cases v <;> simp [branch, value, ih, h, truthy]

theorem preserve (old new : Nat → Evidence) (e : Expr) (v : Value) (xs : List Nat)
    (runOld : PredicateTree.eval (value ∘ old) e = some (v, xs))
    (stable : ∀ i ∈ xs, branch (new i) = branch (old i)) :
    ∃ w, PredicateTree.eval (value ∘ new) e = some (w, xs) ∧ truthy w = truthy v := by
  apply reuseValues _ _ _ _ _ runOld
  intro i hi
  simpa [projects] using stable i hi

#print axioms preserve
end Sigfactory.PredicateOperand
