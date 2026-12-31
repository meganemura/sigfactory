/-
  A parameter stored in an instance variable and handed on by another method
  of the same object takes what the callee takes on every trace that calls
  that method, and keeps to the callee's signature on every trace at all.

  Extends `verification/interface_parameters/HandedOn.lean` to an object
  whose methods only read the stored variable without changing it.
-/

namespace Sigfactory.StoredHandedOn

variable {V : Type}

/-- A method body, as far as one stored variable goes. -/
inductive Body (V : Type) where
  | done
  | stop
  | hand (next : Body V)
  | change (make : V → V) (next : Body V)
  | other (next : Body V)
  | choose (way : V → Bool) (yes no : Body V)

/-- What one method run hands to the callee. -/
def handed : Body V → V → List V
  | .done, _ => []
  | .stop, _ => []
  | .hand next, v => v :: handed next v
  | .change make next, v => make v :: handed next v
  | .other next, v => handed next v
  | .choose way yes no, v => if way v then handed yes v else handed no v

/-- Whether one method run ends without an exception of its own. -/
def ends : Body V → V → Bool
  | .done, _ => true
  | .stop, _ => false
  | .hand next, v => ends next v
  | .change _ next, v => ends next v
  | .other next, v => ends next v
  | .choose way yes no, v => if way v then ends yes v else ends no v

/-- After the first hand-off (or in any other method of the class):
    only the stored value itself or nothing goes to the callee. -/
def only : Body V → Bool
  | .done => true
  | .stop => true
  | .hand next => only next
  | .change _ _ => false
  | .other next => only next
  | .choose _ yes no => only yes && only no

/-- Every way through the method that ends hands the stored value on,
    and nothing else goes to that place of the callee. -/
def always : Body V → Bool
  | .done => false
  | .stop => true
  | .hand next => only next
  | .change _ _ => false
  | .other next => always next
  | .choose _ yes no => always yes && always no

theorem only_the_value (body : Body V) (h : only body = true) (v : V) :
    ∀ w ∈ handed body v, w = v := by
  induction body with
  | done => intro w found; cases found
  | stop => intro w found; cases found
  | hand next ih =>
    intro w found
    simp only [handed, List.mem_cons] at found
    cases found with
    | inl same => exact same
    | inr later => exact ih (by simpa [only] using h) w later
  | change make next _ => simp [only] at h
  | other next ih => exact ih (by simpa [only] using h)
  | choose way yes no ihYes ihNo =>
    simp only [only, Bool.and_eq_true] at h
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

/-- A trace of calls made on an object after `initialize` stored `v`. -/
def handedTrace : List (Body V) → V → List V
  | [], _ => []
  | m :: ms, v => handed m v ++ handedTrace ms v

/-- The object trace keeps to the callee's signature: every value handed
    over by any call in the trace is one that `T` takes. -/
def KeepsTrace (T : V → Prop) (trace : List (Body V)) (v : V) : Prop :=
  ∀ w ∈ handedTrace trace v, T w

/-- If no method in the class hands a changed value (`only m = true`),
    then any value accepted by `T` keeps to `T` on every trace of the object. -/
theorem keeps_all_traces (T : V → Prop) (trace : List (Body V))
    (hOnly : ∀ m ∈ trace, only m = true) (v : V) (hv : T v) :
    KeepsTrace T trace v := by
  induction trace with
  | nil => intro w hw; cases hw
  | cons m ms ih =>
    intro w hw
    simp only [handedTrace, List.mem_append] at hw
    cases hw with
    | inl hm =>
      have eq := only_the_value m (hOnly m (by simp)) v w hm
      rw [eq]; exact hv
    | inr hms =>
      exact ih (fun m' hm' => hOnly m' (by simp [hm'])) w hms

/-- If a trace calls a method `m` that always hands the stored value on
    and ends without raising, then `KeepsTrace T trace v` implies `T v`. -/
theorem trace_calling_hander_needs (T : V → Prop) (trace : List (Body V)) (m : Body V)
    (hm : m ∈ trace) (hAlways : always m = true) (v : V) (hEnds : ends m v = true)
    (hKeeps : KeepsTrace T trace v) : T v := by
  induction trace with
  | nil => cases hm
  | cons x xs ih =>
    simp only [List.mem_cons] at hm
    cases hm with
    | inl eq =>
      subst eq
      have ⟨there, _⟩ := handed_the_value m hAlways v hEnds
      exact hKeeps v (by simp [handedTrace, there])
    | inr later =>
      apply ih later
      intro w hw
      exact hKeeps w (by simp [handedTrace, hw])

/-- **Equivalence on any trace that invokes a handing method.**
    When every method of the class only hands the stored value unchanged,
    and the trace calls at least one method `m` with `always m = true`
    that ends normally, the trace keeps to `T` iff `T v`. -/
theorem same_as_the_callee_on_object (T : V → Prop) (trace : List (Body V)) (m : Body V)
    (hOnly : ∀ x ∈ trace, only x = true)
    (hm : m ∈ trace) (hAlways : always m = true) (v : V) (hEnds : ends m v = true) :
    KeepsTrace T trace v ↔ T v :=
  ⟨trace_calling_hander_needs T trace m hm hAlways v hEnds,
   keeps_all_traces T trace hOnly v⟩

/-- **Counterexample when no handing method is called.**
    Constructing the object with a value outside `T` and never calling
    the handing method keeps to `T` vacuously, even though `¬ T v`. -/
theorem never_called_is_not_enough :
    ∃ (T : Bool → Prop) (trace : List (Body Bool)) (v : Bool),
      KeepsTrace T trace v ∧ ¬ T v :=
  ⟨fun v => v = true, [.done], false, by intro w hw; simp [handedTrace, handed] at hw, by decide⟩

end Sigfactory.StoredHandedOn
