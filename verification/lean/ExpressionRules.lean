import CoreRubyCheck
import DeriveRbs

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

namespace Sigfactory.CoreRuby.Chain

/-- A successful answer must hold on every terminating value evaluation.
This stronger form allows a child to start from a changed heap. -/
def ValueRuleSound (rule : Expr → Option Ty) : Prop :=
  ∀ {lib p self e s₁ s₂ v t}, rule e = some t →
    Eval lib p self e s₁ s₂ (.val v) → v.hasTy t

def assignmentValue (child : Expr → Option Ty) : Expr → Option Ty
  | .ivarWrite _ rhs => child rhs
  | _ => none

theorem assignmentValue_sound {child} (h : ValueRuleSound child) :
    ValueRuleSound (assignmentValue child) := by
  intro lib p self e s₁ s₂ v t ht he
  cases e <;> simp [assignmentValue] at ht
  cases he with
  | ivarWrite hr => exact h ht hr

/-- No call or distinct expression intervenes between this write and read.
Only the value of the sequence is refined. The field still starts at nil. -/
def immediateRead (child : Expr → Option Ty) : Expr → Option Ty
  | .seq (.ivarWrite x rhs) (.ivarRead y) => if x = y then child rhs else none
  | _ => none

theorem immediateRead_sound {child} (h : ValueRuleSound child) :
    ValueRuleSound (immediateRead child) := by
  intro lib p self e s₁ s₂ v t ht he
  unfold immediateRead at ht
  split at ht
  next x rhs y =>
    split at ht
    next eq =>
      subst y
      cases he with
      | seq write read =>
        cases write with
        | ivarWrite arg =>
          cases read with
          | ivarRead obj =>
            simp only [State.writeIvar, eq_self, ite_true] at obj
            split at obj
            · cases obj
              simpa using h ht arg
            · contradiction
    · contradiction
  · contradiction

#print axioms immediateRead_sound

def sameValue : Option Ty → Option Ty → Option Ty
  | some a, some b => if a = b then some a else none
  | _, _ => none

theorem sameValue_spec (a b : Option Ty) : sameValue a b = (if a = b then a else none) := by
  cases a <;> cases b <;> simp [sameValue]

def commonBranch (child : Expr → Option Ty) : Expr → Option Ty
  | .branch _ left right =>
    sameValue (child left) (child right)
  | _ => none

theorem commonBranch_sound {child} (h : ValueRuleSound child) :
    ValueRuleSound (commonBranch child) := by
  intro lib p self e s₁ s₂ v t ht he
  cases e <;> simp [commonBranch, sameValue_spec] at ht
  obtain ⟨eq, left⟩ := ht
  cases he with
  | branchTrue _ hl => exact h left hl
  | branchFalse _ hr => exact h (eq.symm.trans left) hr

/-- The first successful rule wins. Soundness is independent of the order
or multiplicity of the rules, even if they give different answers. -/
def chooseValue : List (Expr → Option Ty) → Expr → Option Ty
  | [], _ => none
  | rule :: rest, e =>
    match rule e with
    | some t => some t
    | none => chooseValue rest e

theorem chooseValue_sound (rules : List (Expr → Option Ty))
    (good : ∀ rule ∈ rules, ValueRuleSound rule) :
    ValueRuleSound (chooseValue rules) := by
  induction rules with
  | nil => intro _ _ _ _ _ _ _ _ ht; contradiction
  | cons rule rest ih =>
    intro lib p self e s₁ s₂ v t ht he
    simp only [chooseValue] at ht
    split at ht
    · rename_i eq
      exact good rule (by simp) (eq.trans ht) he
    · exact ih (fun r hr => good r (by simp [hr])) ht he

theorem chosenExprTySound {lib Γ p reach sub c rules}
    (good : ∀ rule ∈ rules, ValueRuleSound rule) :
    ExprTySound lib Γ p reach sub c (chooseValue rules) := by
  intro _ _ _ _ _ _ _ _ ht _ he
  exact chooseValue_sound rules good ht he

open Sigfactory.CoreRubyCheck

def valueRules : List (Expr → Option Ty) :=
  [literalExprTy, assignmentValue literalExprTy, commonBranch literalExprTy, immediateRead literalExprTy]

theorem allValuesSound : ValueRuleSound (chooseValue valueRules) := by
  have base : ValueRuleSound literalExprTy := by
    intro _ _ _ _ _ _ _ _ ht he
    exact literalValue ht he
  apply chooseValue_sound
  intro rule member
  simp only [valueRules, List.mem_cons, List.not_mem_nil, or_false] at member
  rcases member with rfl | rfl | rfl | rfl
  · exact base
  · exact assignmentValue_sound base
  · exact commonBranch_sound base
  · exact immediateRead_sound base

theorem valueRules_sound {lib Γ p reach sub c} :
    ExprTySound lib Γ p reach sub c (chooseValue valueRules) := by
  intro _ _ _ _ _ _ _ _ ht _ he
  exact allValuesSound ht he

#print axioms valueRules_sound


example : chooseValue [assignmentValue literalExprTy, commonBranch literalExprTy]
    (.branch (.lit .bool) (.lit .int) (.lit .int)) = some .int := by decide
example : commonBranch literalExprTy
    (.branch (.lit .bool) (.lit .int) (.lit .str)) = none := by decide
example : assignmentValue literalExprTy (.ivarWrite "@count" (.lit .int)) = some .int := by decide

#print axioms assignmentValue_sound
#print axioms commonBranch_sound
#print axioms chosenExprTySound
end Sigfactory.CoreRuby.Chain
