import MemoBlock

namespace MemoEffects
open MemoResult MemoBlock Truthiness

-- Normal exits only. A call may keep, replace or arbitrarily affect
-- the caller's field through an alias. Include callbacks in its summary.
inductive Effect where
  | keep | put (v : Value) | unknown
  | seq (a b : Effect) | alt (a b : Effect) | repeatAny (body : Effect)

inductive Runs : Effect → Value → Value → Prop where
  | keep : Runs .keep x x
  | put : Runs (.put v) x v
  | unknown : Runs .unknown x y
  | seq : Runs a x y → Runs b y z → Runs (.seq a b) x z
  | left : Runs a x y → Runs (.alt a b) x y
  | right : Runs b x y → Runs (.alt a b) x y
  | zero : Runs (.repeatAny a) x x
  | more : Runs a x y → Runs (.repeatAny a) y z → Runs (.repeatAny a) x z

def safe (m : Nat) (v : Value) : Bool :=
  !truth v || decide (tag v = .named m)

-- True means every possible normal exit satisfies the field invariant.
def transfer (m : Nat) (ok : Bool) : Effect → Bool
  | .keep => ok
  | .put v => safe m v
  | .unknown => false
  | .seq a b => transfer m (transfer m ok a) b
  | .alt a b => transfer m ok a && transfer m ok b
  | .repeatAny a => ok && transfer m ok a

theorem sound (m : Nat) {e x y} (r : Runs e x y) (ok : Bool)
    (prior : ok = true → safe m x = true)
    (accepted : transfer m ok e = true) : safe m y = true := by
  induction r generalizing ok with
  | keep | zero => apply prior; simp_all [transfer]
  | put => exact accepted
  | unknown => contradiction
  | seq _ _ ih1 ih2 => exact ih2 _ (ih1 ok prior) accepted
  | left _ ih => exact ih ok prior (Bool.and_eq_true_iff.mp accepted).1
  | right _ ih => exact ih ok prior (Bool.and_eq_true_iff.mp accepted).2
  | more _ _ ih1 ih2 =>
    exact ih2 ok (fun _ => ih1 ok prior (Bool.and_eq_true_iff.mp accepted).2) accepted

theorem normal (m : Nat) {e x y} (r : Runs e x y)
    (accepted : transfer m (safe m x) e = true)
    (arg : Option Value) (build : Value → Option Nat) :
    valid m (MemoOptional.evaluate m y arg build) := by
  apply (terminal m arg build y).mpr
  simpa [safe] using sound m r _ id accepted

#print axioms normal

-- In this abstraction all choices are independent. One iteration
-- witnesses failure when zero iterations do not.
theorem witness (m : Nat) (e : Effect) (x : Value) :
    ∃ y, Runs e x y ∧ safe m y = transfer m (safe m x) e := by
  induction e generalizing x with
  | keep => exact ⟨_, .keep, rfl⟩
  | put v => exact ⟨_, .put, rfl⟩
  | unknown => exact ⟨.trueValue, .unknown, rfl⟩
  | seq a b ia ib =>
    obtain ⟨y, ha, ea⟩ := ia x
    obtain ⟨z, hb, eb⟩ := ib y
    exact ⟨z, .seq ha hb, by rw [eb, ea]; rfl⟩
  | alt a b ia ib =>
    cases h : transfer m (safe m x) a with
    | false =>
      obtain ⟨y, r, eq⟩ := ia x
      exact ⟨y, .left r, by simp [transfer, eq, h]⟩
    | true =>
      obtain ⟨y, r, eq⟩ := ib x
      exact ⟨y, .right r, by simp [transfer, eq, h]⟩
  | repeatAny a ih =>
    cases h : safe m x with
    | false => exact ⟨x, .zero, by simp [transfer, h]⟩
    | true =>
      obtain ⟨y, r, eq⟩ := ih x
      exact ⟨y, .more r .zero, by simp [transfer, eq, h]⟩

theorem exact (m : Nat) (e : Effect) (x : Value) :
    transfer m (safe m x) e = true ↔ ∀ y, Runs e x y → safe m y = true := by
  constructor
  · exact fun h _ r => sound m r _ id h
  · intro all
    obtain ⟨y, r, eq⟩ := witness m e x
    exact eq.symm.trans (all y r)

#print axioms exact
end MemoEffects
