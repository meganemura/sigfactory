namespace Chain.Locals

variable {Name Value : Type}
abbrev Env (N V : Type) := N → V

inductive Trace (step : Env Name Value → Env Name Value → Prop) :
    Env Name Value → Env Name Value → Prop where
  | done {s} : Trace step s s
  | more {s u t} : step s u → Trace step u t → Trace step s t

theorem unchanged {step : Env Name Value → Env Name Value → Prop} {x : Name}
    (preserve : ∀ s t, step s t → t x = s x)
    {s t} (path : Trace step s t) : t x = s x := by
  induction path with
  | done => rfl
  | more h _ ih => exact ih.trans (preserve _ _ h)

theorem forward {step : Env Name Value → Env Name Value → Prop}
    {x : Name} {ok : Value → Prop} {read : Env Name Value}
    (covers : ∃ initial, ok (initial x) ∧ Trace step initial read)
    (preserve : ∀ s t, step s t → t x = s x) : ok (read x) := by
  obtain ⟨initial, h, path⟩ := covers
  rw [unchanged preserve path]
  exact h

-- A preceding assignment inside an optional branch does not dominate
-- the read. The skipped branch leaves the original value in place.
def branch (taken : Bool) (s : Env Unit Bool) : Env Unit Bool :=
  if taken then fun _ => true else s

theorem skipped : branch false (fun _ => false) () ≠ true := by decide

#print axioms unchanged
#print axioms forward
#print axioms skipped
end Chain.Locals
