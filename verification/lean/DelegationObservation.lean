import DelegationCache

namespace Sigfactory.DelegationObservation
open GeneratedDelegation DelegationCache DelegationTemplate Lookup PartialLookup

-- Observe the effective named method, not merely a cache entry.
def confirmed (p : Pins) (st : State) :=
  GeneratedDelegation.check p {st with phase := .named}

-- Every history consistent with an observed effective installation
-- supports the same reuse decision. No initial cache is supplied.
theorem independent (p st owner c rs r)
    (ok : confirmed p st = true)
    (ys : List Lookup.Slot) (fits : Fits st.original ys)
    (installed : resolve ys = some (selected owner c rs r)) :
    reuse owner c rs r p st = true := by
  have v := (GeneratedDelegation.exact _ _).mp ok
  have same : selected owner c rs r = p.named :=
    Option.some.inj (installed.symm.trans (v.2 ys fits))
  exact Bool.and_eq_true_iff.mpr ⟨beq_iff_eq.mpr same, ok⟩

theorem sound (p st) (ok : confirmed p st = true)
    (body : Nat → Body) (review : body p.named = .named .selector .selector)
    (ys : List Lookup.Slot) (fits : Fits st.original ys) (f : Frame) :
    ∃ id, resolve ys = some id ∧ deliver f (body id) = some f ∧
      resolves p.target st.target := by
  have v := (GeneratedDelegation.exact _ _).mp ok
  exact ⟨p.named, v.2 ys fits, by rw [review]; exact preserves _ rfl _, v.1⟩

-- Lookup of either method may independently invalidate this check.
theorem invalidate (p : Pins) (st : State) (ys zs : List Lookup.Slot) (h : Fits st.original ys) (t : Fits st.target zs)
    (changed : resolve ys ≠ some p.named ∨ resolve zs ≠ some p.target) :
    confirmed p st = false := by
  cases ok : confirmed p st with
  | false => rfl
  | true =>
    have v := (GeneratedDelegation.exact _ _).mp ok
    exact False.elim (changed.elim (fun bad => bad (v.2 ys h)) (fun bad => bad (v.1 zs t)))

#print axioms independent
#print axioms sound
#print axioms invalidate
end Sigfactory.DelegationObservation
