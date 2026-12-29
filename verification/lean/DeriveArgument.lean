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

theorem deriveArgument_value {lib p self es e s₁ s₂ v r}
    (hd : deriveArgument es = some r)
    (covered : e ∈ es)
    (he : Eval lib p self e s₁ s₂ (.val v)) :
    ∃ t, r = ofTy t ∧ v.hasTy t := by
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
        refine ⟨t, rfl, ?_⟩
        apply literalValue _ he
        rcases List.mem_cons.mp covered with rfl | h
        · exact ht
        · exact agreeArgs_mem ok h
      · contradiction

theorem deriveArgument_sound {lib p self es e s₁ s₂ v r}
    (hd : deriveArgument es = some r)
    (covered : e ∈ es)
    (he : Eval lib p self e s₁ s₂ (.val v)) (anc) :
    r.holds anc v := by
  obtain ⟨t, rfl, h⟩ := deriveArgument_value hd covered he
  exact ofTy_holds anc h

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
/-- The binding premise tracks values, without supplying a type. Every
successful read at a reachable annotated write must come from a covered
single argument. Reassignment and unaccounted callers need separate evidence. -/
def ArgumentOrigin (lib : LibStep) (p : Program) (inner : Expr) (calls : List Expr) : Prop :=
  ∀ self s₁ s₂ v, Eval lib p self inner s₁ s₂ (.val v) →
    ∃ caller e before after, e ∈ calls ∧ EvalList lib p caller [e] before after [v]

private theorem ofTy_injective {a b : Ty} (h : ofTy a = ofTy b) : a = b := by
  cases a <;> cases b <;> simp_all [ofTy]

theorem argumentGivenSound {lib Γ p reach sub c x₀}
    (sites : ∀ site ty inner,
      Expr.given site ty inner ∈ Program.writesReachable reach c x₀ p →
      ∃ inventory calls, List.Perm inventory calls ∧
        deriveArgument inventory = some (ofTy ty) ∧ ArgumentOrigin lib p inner calls) :
    GivenSound lib Γ p reach sub c x₀ := by
  intro x ts self site ty inner s₁ s₂ v _ mem _ read
  obtain ⟨inventory, calls, order, derived, origin⟩ := sites site ty inner mem
  obtain ⟨caller, e, before, after, covered, args⟩ := origin self s₁ s₂ v read
  have member := order.mem_iff.mpr covered
  cases args with
  | cons first _ =>
    obtain ⟨t, eq, value⟩ := deriveArgument_value derived member first
    exact (ofTy_injective eq).symm ▸ value

#print axioms argumentGivenSound
/-- A promised parameter must hold at method entry. Parsing a declaration
does not supply this premise. -/
theorem copyAtEntry {lib p self x t entry v} (value : Val.hasTy v t) :
    Eval lib p self (.ivarWrite x (.lit t)) entry (entry.writeIvar self x v) (.val v) :=
  .ivarWrite (.lit value)

#print axioms copyAtEntry


/-- A direct copy needs no second evaluation of the caller's expression.
The abstract literal admits the very same value, including object identity.
This is a forward simulation of one write, not a claim about aliasing,
argument discovery or other statements in a Ruby method. -/
theorem directWrite_simulates {lib p caller inventory calls e before after v r}
    (derived : deriveArgument inventory = some r)
    (order : List.Perm inventory calls)
    (covered : e ∈ calls)
    (args : EvalList lib p caller [e] before after [v])
    (self : ObjId) (x : IvarName) (entry : State) :
    ∃ t, r = ofTy t ∧
      Eval lib p self (.ivarWrite x (.lit t)) entry (entry.writeIvar self x v) (.val v) := by
  cases args with
  | cons first _ =>
    obtain ⟨t, eq, value⟩ := deriveArgument_value derived (order.mem_iff.mpr covered) first
    exact ⟨t, eq, copyAtEntry value⟩

#print axioms directWrite_simulates
end Sigfactory.CoreRuby.Chain
