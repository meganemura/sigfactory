/-
  A parameter that a method hands on takes what the callee takes.

  `def self.generate!(scope:) = create!(scope: scope)`: `create!` has a
  signature that says which values it takes there. This file says what
  that makes of `generate!`. It asks nothing of what the callee does with
  the value, so it holds for any signature: one that says what raises, and
  one that says what the callee is meant to be given.
-/

namespace Sigfactory.HandedOn

variable {V : Type}

/-- A body, as far as one parameter goes. `hand` gives the callee the value
    that was passed, `change` gives it something made from the value, `other`
    is any other step, `choose` goes one of two ways, and `stop` ends the
    run with an exception. -/
inductive Body (V : Type) where
  | done
  | stop
  | hand (next : Body V)
  | change (make : V → V) (next : Body V)
  | other (next : Body V)
  | choose (way : V → Bool) (yes no : Body V)

/-- What a run hands to the callee. -/
def handed : Body V → V → List V
  | .done, _ => []
  | .stop, _ => []
  | .hand next, v => v :: handed next v
  | .change make next, v => make v :: handed next v
  | .other next, v => handed next v
  | .choose way yes no, v => if way v then handed yes v else handed no v

/-- Whether a run ends without an exception of the body's own. -/
def ends : Body V → V → Bool
  | .done, _ => true
  | .stop, _ => false
  | .hand next, v => ends next v
  | .change _ next, v => ends next v
  | .other next, v => ends next v
  | .choose way yes no, v => if way v then ends yes v else ends no v

/-- Read from the text alone: every way that ends hands the value on, and
    nothing else goes to that place of the callee. -/
def always : Body V → Bool
  | .done => false
  | .stop => true
  | .hand next => only next
  | .change _ _ => false
  | .other next => always next
  | .choose _ yes no => always yes && always no
where
  /-- After the first time, the value or nothing. -/
  only : Body V → Bool
    | .done => true
    | .stop => true
    | .hand next => only next
    | .change _ _ => false
    | .other next => only next
    | .choose _ yes no => only yes && only no

/-- The run keeps to the callee's signature: each value it hands over is
    one that the signature takes. -/
def Keeps (T : V → Prop) (body : Body V) (v : V) : Prop :=
  ∀ w ∈ handed body v, T w

theorem only_the_value (body : Body V) (h : always.only body = true) (v : V) :
    ∀ w ∈ handed body v, w = v := by
  induction body with
  | done => intro w found; cases found
  | stop => intro w found; cases found
  | hand next ih =>
    intro w found
    simp only [handed, List.mem_cons] at found
    cases found with
    | inl same => exact same
    | inr later => exact ih (by simpa [always.only] using h) w later
  | change make next _ => simp [always.only] at h
  | other next ih => exact ih (by simpa [always.only] using h)
  | choose way yes no ihYes ihNo =>
    simp only [always.only, Bool.and_eq_true] at h
    intro w found
    simp only [handed] at found
    split at found
    · exact ihYes h.1 w found
    · exact ihNo h.2 w found

theorem handed_the_value (body : Body V) (h : always body = true) (v : V) (ended : ends body v = true) :
    v ∈ handed body v ∧ ∀ w ∈ handed body v, w = v := by
  induction body with
  | done => simp [always] at h
  | stop => simp [ends] at ended
  | hand next _ =>
    refine ⟨by simp [handed], ?_⟩
    intro w found
    simp only [handed, List.mem_cons] at found
    cases found with
    | inl same => exact same
    | inr later => exact only_the_value next (by simpa [always] using h) v w later
  | change make next _ => simp [always] at h
  | other next ih => exact ih (by simpa [always] using h) (by simpa [ends] using ended)
  | choose way yes no ihYes ihNo =>
    simp only [always, Bool.and_eq_true] at h
    simp only [ends] at ended
    simp only [handed]
    split
    · rename_i taken; exact ihYes h.1 (by simpa [taken] using ended)
    · rename_i taken; exact ihNo h.2 (by simpa [taken] using ended)

/-- **The two types are the same.** A call of the method keeps to the
    callee's signature exactly where the value is one that the callee
    takes. So to refuse the call for any other value is to refuse what the
    checker refuses when the callee is called directly, no more and no
    less. -/
theorem same_as_the_callee (T : V → Prop) (body : Body V) (h : always body = true) (v : V) (ended : ends body v = true) :
    Keeps T body v ↔ T v := by
  have ⟨there, only⟩ := handed_the_value body h v ended
  constructor
  · intro keeps; exact keeps v there
  · intro taken w found; rw [only w found]; exact taken

/-- No wider type does: whatever type the parameter gets, if each run of it
    keeps to the callee's signature, it takes only what the callee takes. -/
theorem no_wider (T P : V → Prop) (body : Body V) (h : always body = true)
    (keeps : ∀ v, P v → ends body v = true → Keeps T body v) (v : V) (taken : P v) (ended : ends body v = true) : T v :=
  (same_as_the_callee T body h v ended).mp (keeps v taken ended)

/-- What the callee's type means, the parameter's means too: where the
    callee comes back only for the values it takes, so does the method. -/
theorem raises_as_the_callee (T : V → Prop) (back : V → Prop) (callee : ∀ v, back v → T v)
    (body : Body V) (h : always body = true) (v : V) (ended : ends body v = true)
    (cameBack : ∀ w ∈ handed body v, back w) : T v :=
  callee v (cameBack v (handed_the_value body h v ended).1)

/-- One way that hands the value on is not enough: there, a run may keep to
    the callee's signature with a value that the callee does not take. -/
theorem one_way_is_not_enough :
    ∃ (T : Bool → Prop) (body : Body Bool) (v : Bool), ends body v = true ∧ Keeps T body v ∧ ¬ T v :=
  ⟨fun v => v = true, .choose id (.hand .done) .done, false, by decide, by intro w found; simp [handed] at found, by decide⟩

/-- Nor is a value made from it, as `create!(scope: scope.to_s)` hands over. -/
theorem a_changed_value_is_not_enough :
    ∃ (T : Bool → Prop) (body : Body Bool) (v : Bool), ends body v = true ∧ Keeps T body v ∧ ¬ T v :=
  ⟨fun v => v = true, .change (fun _ => true) .done, false, by decide, by intro w found; simpa [handed] using found, by decide⟩

end Sigfactory.HandedOn
