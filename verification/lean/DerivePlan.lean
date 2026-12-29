import CoreRubyCheck
import DeriveRbs

namespace Sigfactory.CoreRuby.Chain

/-- The plan decoder supplies the two reach tables, the program and query.
Keep the initial nil in an instance variable's type, even before its first write. -/
def dispatch (rule : String) (gamma : List String) (reach sub : Reach)
    (p : Program) (owner item : String) : Option String :=
  match rule with
  | "ivar" => emit (deriveIvar gamma CoreRubyCheck.literalExprTy reach sub p owner item)
  | "result" => emit (deriveResult gamma CoreRubyCheck.literalExprTy reach sub p owner item)
  | _ => none

end Sigfactory.CoreRuby.Chain

namespace Sigfactory.CoreRuby.Chain

open Sigfactory.CoreRubyCheck

theorem literalValue {lib p self e s₁ s₂ v t}
    (ht : literalExprTy e = some t)
    (he : Eval lib p self e s₁ s₂ (.val v)) : v.hasTy t := by
  fun_induction literalExprTy e generalizing s₁ <;> simp_all
  · cases he with
    | lit h => exact h
  · cases he with
    | seq _ last => solve_by_elim

theorem literalSound {lib Γ p reach sub c} :
    ExprTySound lib Γ p reach sub c literalExprTy := by
  intro _ _ _ _ _ _ _ _ ht _ he
  exact literalValue ht he

#print axioms literalSound
end Sigfactory.CoreRuby.Chain
