/-
  A `before_action` callback that either writes a non-nil value to a
  `CurrentAttributes` attribute or halts the request guarantees that the
  attribute is non-nil at any read in the guarded action, provided no
  subsequent step before the read overwrites or resets the attribute.

  Formalizes the soundness condition and counterexample for
  `docs/open-questions/readers-of-current-attributes.md`.
-/

namespace Sigfactory.CurrentGuard

variable {V : Type}

/-- Abstract control-flow program with respect to one `CurrentAttributes` attribute. -/
inductive Prog (V : Type) where
  | done
  | halt
  | setNonNil (v : V) (next : Prog V)
  | setMaybe (ov : Option V) (next : Prog V)
  | nop (next : Prog V)
  | branch (cond : Bool) (yes no : Prog V)

/-- Execution outcome of a program. -/
inductive Outcome (V : Type) where
  | halted
  | cont (val : Option V)

/-- Sequential composition of two programs. -/
def seq : Prog V → Prog V → Prog V
  | .done, q => q
  | .halt, _ => .halt
  | .setNonNil v next, q => .setNonNil v (seq next q)
  | .setMaybe ov next, q => .setMaybe ov (seq next q)
  | .nop next, q => .nop (seq next q)
  | .branch cond yes no, q => .branch cond (seq yes q) (seq no q)

/-- Execute a program on the current attribute state. -/
def exec : Prog V → Option V → Outcome V
  | .done, s => .cont s
  | .halt, _ => .halted
  | .setNonNil v next, _ => exec next (some v)
  | .setMaybe ov next, _ => exec next ov
  | .nop next, s => exec next s
  | .branch cond yes no, s => if cond then exec yes s else exec no s

/-- Static check: given whether the attribute is currently guaranteed non-nil
    (`known`), returns whether every non-halting path ends with it non-nil. -/
def check : Bool → Prog V → Bool
  | known, .done => known
  | _, .halt => true
  | _, .setNonNil _ next => check true next
  | _, .setMaybe _ next => check false next
  | known, .nop next => check known next
  | known, .branch _ yes no => check known yes && check known no

/-- Static check for a `before_action` callback starting from unknown state. -/
def guardsAttr (cb : Prog V) : Bool :=
  check false cb

/-- Static check for an action prefix: preserves a guaranteed non-nil attribute. -/
def preservesAttr (pre : Prog V) : Bool :=
  check true pre

theorem exec_seq (p q : Prog V) (s : Option V) :
    exec (seq p q) s =
      match exec p s with
      | .halted => .halted
      | .cont s' => exec q s' := by
  induction p generalizing s with
  | done => rfl
  | halt => rfl
  | setNonNil v next ih => exact ih (some v)
  | setMaybe ov next ih => exact ih ov
  | nop next ih => exact ih s
  | branch cond yes no ihYes ihNo =>
    simp only [seq, exec]
    split
    · exact ihYes s
    · exact ihNo s

theorem check_sound (p : Prog V) (known : Bool) (s : Option V)
    (hKnown : known = true → s.isSome = true) (hCheck : check known p = true) :
    match exec p s with
    | .halted => True
    | .cont s' => s'.isSome = true := by
  induction p generalizing known s with
  | done =>
    simp only [exec]
    exact hKnown hCheck
  | halt =>
    simp only [exec]
  | setNonNil v next ih =>
    exact ih true (some v) (fun _ => rfl) (by simpa [check] using hCheck)
  | setMaybe ov next ih =>
    exact ih false ov (fun h => by cases h) (by simpa [check] using hCheck)
  | nop next ih =>
    exact ih known s hKnown (by simpa [check] using hCheck)
  | branch cond yes no ihYes ihNo =>
    simp only [check, Bool.and_eq_true] at hCheck
    cases cond with
    | true => exact ihYes known s hKnown hCheck.1
    | false => exact ihNo known s hKnown hCheck.2

/-- **Main soundness theorem.**
    If a `before_action` chain satisfies `guardsAttr cb = true` and the action
    prefix before a read satisfies `preservesAttr pre = true`, then starting
    from any attribute state `s0`, executing `seq cb pre` either halts or
    reaches the read with a non-nil (`isSome = true`) attribute value. -/
theorem guarded_action_is_non_nil (cb pre : Prog V) (s0 : Option V)
    (hGuard : guardsAttr cb = true) (hPre : preservesAttr pre = true) :
    match exec (seq cb pre) s0 with
    | .halted => True
    | .cont s' => s'.isSome = true := by
  rw [exec_seq]
  have hCb := check_sound cb false s0 (fun h => by cases h) hGuard
  cases hExec : exec cb s0 with
  | halted => trivial
  | cont s1 =>
    rw [hExec] at hCb
    exact check_sound pre true s1 (fun _ => hCb) hPre

/-- **Counterexample when an intermediate step overwrites or resets the attribute.**
    Even when `guardsAttr cb = true`, a `setMaybe none` (such as `Current.reset`)
    between the callback and the read leaves the attribute `none`. -/
theorem overwrite_breaks_guard :
    ∃ (cb pre : Prog Unit) (s0 : Option Unit),
      guardsAttr cb = true ∧ exec (seq cb pre) s0 = .cont none :=
  ⟨.setNonNil () .done, .setMaybe none .done, none, rfl, rfl⟩

end Sigfactory.CurrentGuard
