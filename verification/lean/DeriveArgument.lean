import DerivePlan

namespace Sigfactory.CoreRuby.Chain
open Sigfactory.CoreRubyCheck

/-- One required positional parameter. The caller supplies a complete
inventory for the selected body. No observation at runtime supplies a type. -/
def agreeArgs (t : Ty) : List Expr → Bool
  | [] => true
  | e :: es => literalExprTy e == some t && agreeArgs t es

def deriveArgument : List Expr → Option Rbs
  | [] => none
  | e :: es =>
    match literalExprTy e with
    | none => none
    | some t => if agreeArgs t es then some (ofTy t) else none

theorem agreeArgs_mem {t es e} (ok : agreeArgs t es = true) (mem : e ∈ es) :
    literalExprTy e = some t := by
  induction es with
  | nil => simp at mem
  | cons a rest ih =>
    simp only [agreeArgs, Bool.and_eq_true, beq_iff_eq] at ok
    rcases List.mem_cons.mp mem with rfl | h
    · exact ok.1
    · exact ih ok.2 h

theorem deriveArgument_sound {lib p self es e s₁ s₂ v r}
    (hd : deriveArgument es = some r)
    (covered : e ∈ es)
    (he : Eval lib p self e s₁ s₂ (.val v)) (anc) :
    r.holds anc v := by
  cases es with
  | nil => contradiction
  | cons a rest =>
    simp only [deriveArgument] at hd
    split at hd
    · contradiction
    next t ht =>
      split at hd
      next ok =>
        cases hd
        apply ofTy_holds
        apply literalValue _ he
        rcases List.mem_cons.mp covered with rfl | h
        · exact ht
        · exact agreeArgs_mem ok h
      · contradiction

example : deriveArgument [] = none := by decide
example : deriveArgument [.lit .int, .lit .str] = none := by decide
example : deriveArgument [.lit .int, .ivarRead "@price"] = none := by decide
example : emit (deriveArgument [.lit .int, .lit .int]) = some "::Integer" := by decide

#print axioms deriveArgument_sound
def writeArgument (es : List Expr) := emit (deriveArgument es)

/-- The extracted spelling applies to each successful single-argument
evaluation covered by the inventory, regardless of caller enumeration. -/
theorem writeArgument_sound {lib p self es calls e s₁ s₂ v text}
    (hd : writeArgument es = some text)
    (order : List.Perm es calls)
    (covered : e ∈ calls)
    (he : EvalList lib p self [e] s₁ s₂ [v]) (anc) :
    ∃ r, Spells r text ∧ r.holds anc v := by
  obtain ⟨r, hr, hs⟩ := emit_spec hd
  cases he with
  | cons first _ =>
    exact ⟨r, hs, deriveArgument_sound hr (order.mem_iff.mpr covered) first anc⟩

#print axioms writeArgument_sound
end Sigfactory.CoreRuby.Chain
