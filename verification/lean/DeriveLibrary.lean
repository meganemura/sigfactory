import DeriveArgument

namespace Sigfactory.CoreRuby.Chain

/-- The key must identify one resolved signature application, including
receiver, overload and locked version. A frame premise alone says nothing
about the return value. -/
def resultKey (key : String) := "H_result:" ++ key

def LibraryResult (lib : LibStep) (key : String) (ty : Ty) : Prop :=
  ∀ s s' v, lib [resultKey key] s s' v → v.hasTy ty

def libraryType (gamma : List String) (key : String) (ty : Ty) : Expr → Option Ty
  | .ext [id] _ _ _ =>
    if key != "" && id == resultKey key && gamma.contains (resultKey key) then some ty else none
  | _ => none

theorem libraryType_sound {lib p self gamma key ty e s₁ s₂ v t}
    (contract : LibraryResult lib key ty)
    (selected : libraryType gamma key ty e = some t)
    (ev : Eval lib p self e s₁ s₂ (.val v)) : v.hasTy t := by
  unfold libraryType at selected
  split at selected
  · split at selected
    next h =>
      simp only [Bool.and_eq_true, beq_iff_eq] at h
      obtain ⟨⟨_, hid⟩, _⟩ := h
      subst_vars
      cases selected
      cases ev with
      | ext _ _ _ step => exact contract _ _ _ step
    · contradiction
  · contradiction

def writeLibrary (gamma : List String) (key : String) (ty : Ty) (e : Expr) :=
  emit ((libraryType gamma key ty e).map ofTy)

theorem writeLibrary_sound {lib p self gamma key ty e s₁ s₂ v text}
    (contract : LibraryResult lib key ty)
    (selected : writeLibrary gamma key ty e = some text)
    (ev : Eval lib p self e s₁ s₂ (.val v)) (anc) :
    ∃ r, Spells r text ∧ r.holds anc v := by
  obtain ⟨r, hr, hs⟩ := emit_spec selected
  cases ht : libraryType gamma key ty e with
  | none => simp [ht] at hr
  | some t =>
    simp only [ht, Option.map_some, Option.some.injEq] at hr
    subst r
    exact ⟨_, hs, ofTy_holds anc (libraryType_sound contract ht ev)⟩

example : writeLibrary [] "price" .int (.ext ["H_result:price"] none [] none) = none := by decide
example : writeLibrary ["H_result:price"] "price" .int (.ext ["H_result:other"] none [] none) = none := by decide
example : writeLibrary ["H_result:price"] "price" .int (.ext ["H_result:price"] none [] none) =
    some "::Integer" := by decide

#print axioms writeLibrary_sound
end Sigfactory.CoreRuby.Chain
