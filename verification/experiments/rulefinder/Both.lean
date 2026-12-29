-- Generated with ruby exits.rb --both
def inferred (normalArray normalDispatch noBreak breakArray breakDispatch noNormal : Bool) : Bool :=
  (normalArray && normalDispatch && noBreak) || (noBreak && noNormal) || (normalArray && normalDispatch && breakArray && breakDispatch) || (breakArray && breakDispatch && noNormal)
-- Independent relational semantics. No constraint on a missing contract.
inductive Exit where
  | normal
  | escaped

def Run (a d n b e m : Bool) (path : Exit) (array result : Bool) : Prop :=
  match path with
  | .normal => m = false ∧ (a = true → array = true) ∧ (d = true → array = true → result = true)
  | .escaped => n = false ∧ (b = true → array = true) ∧
      (e = true → array = true → result = true)

theorem sound (a d n b e m : Bool) (path : Exit) (array result : Bool)
    (guard : inferred a d n b e m = true)
    (run : Run a d n b e m path array result) : result = true := by
  simp only [inferred, Bool.or_eq_true, Bool.and_eq_true] at guard
  cases path <;> simp only [Run] at run <;> rcases guard with h | h <;> grind

theorem complete (a d n b e m : Bool)
    (safe : ∀ path array result, Run a d n b e m path array result → result = true) :
    inferred a d n b e m = true := by
  have normal := safe .normal a (a && d)
  have escaped := safe .escaped b (b && e)
  simp only [Run, Bool.and_eq_true] at normal escaped
  simp only [inferred, Bool.or_eq_true, Bool.and_eq_true]
  grind

#print axioms sound
#print axioms complete

def usable (a d n b e m : Bool) : Bool :=
  inferred a d n b e m && !(n && m)

theorem usable_exact (a d n b e m : Bool) :
    usable a d n b e m = true ↔
      (∃ path array result, Run a d n b e m path array result) ∧
      (∀ path array result, Run a d n b e m path array result → result = true) := by
  simp only [usable, Bool.and_eq_true, Bool.not_eq_true']
  constructor
  · rintro ⟨h, live⟩
    refine ⟨?_, fun p x y => sound a d n b e m p x y h⟩
    cases m
    · exact ⟨.normal, true, true, by simp [Run]⟩
    · exact ⟨.escaped, true, true, by simp_all [Run]⟩
  · rintro ⟨⟨p, x, y, run⟩, safe⟩
    refine ⟨complete a d n b e m safe, ?_⟩
    cases p <;> simp only [Run] at run <;> grind

#print axioms usable_exact
