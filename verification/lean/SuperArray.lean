import ControllerRenders
import ArgumentBinding

namespace Sigfactory.SuperArray
open ControllerRenders ArgumentBinding

-- Elements have already evaluated normally. One unsplatted array is sent.
def payload (guard : Value) (yes no : List Value) (arg : Value) :=
  (if truthy guard then yes else no) ++ [arg]

theorem binds : Binds [.req] ⟨1, []⟩ :=
  (takes_iff_binds ..).mp (by decide)

theorem last (g yes no arg) :
    (payload g yes no arg).getLast? = some arg := by simp [payload]

theorem same (a b yes no x y) (different : yes ≠ no) :
    payload a yes no x = payload b yes no y ↔
      truthy a = truthy b ∧ x = y := by
  have cancel (l r : List Value) :
      l ++ [x] = r ++ [y] ↔ l = r ∧ x = y := by
    constructor
    · intro eq
      have tail := congrArg List.getLast? eq
      simp at tail
      subst y
      exact ⟨List.append_cancel_right eq, rfl⟩
    · rintro ⟨rfl,rfl⟩
      rfl
  unfold payload
  rw [cancel]
  cases ha : truthy a <;> cases hb : truthy b <;> simp [different, Ne.symm different]

theorem lengthChanged (a b yes no x y) (diff : yes.length ≠ no.length) :
    (payload a yes no x).length ≠ (payload b yes no y).length ↔
      truthy a ≠ truthy b := by
  cases ha : truthy a <;> cases hb : truthy b <;>
    simp [payload, ha, hb, diff, Ne.symm diff]

#print axioms same
#print axioms lengthChanged
end Sigfactory.SuperArray
