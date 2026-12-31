namespace GuardedAssignment

variable {S V E : Type}

abbrev Eval (S V E : Type) := S → Except E V × S

def assign (write : V → Eval S V E) (rhs : Eval S V E) : Eval S V E :=
  fun s => match rhs s with
    | (.ok v, t) => write v t
    | (.error e, t) => (.error e, t)

def branch (take : V → Bool) (lhs rhs : Eval S V E) : Eval S V E :=
  fun s => match lhs s with
    | (.ok v, t) => if take v then rhs t else (.ok v, t)
    | (.error e, t) => (.error e, t)

def compound (take : V → Bool) (read : S → V)
    (write : V → Eval S V E) (rhs : Eval S V E) : Eval S V E :=
  fun s =>
    let v := read s
    if take v then
      match rhs s with
      | (.ok w, t) => write w t
      | (.error e, t) => (.error e, t)
    else (.ok v, s)

theorem expand (take : V → Bool) (read : S → V)
    (write : V → Eval S V E) (rhs : Eval S V E) :
    compound take read write rhs =
      branch take (fun s => (.ok (read s), s)) (assign write rhs) := by
  rfl

-- Moving the write outside the branch requires it to be invisible
-- on every skipped path.
theorem outer_iff (take : V → Bool) (read : S → V)
    (write : V → Eval S V E) (rhs : Eval S V E) :
    compound take read write rhs =
      assign write (branch take (fun s => (.ok (read s), s)) rhs) ↔
    ∀ s, take (read s) = false → write (read s) s = (.ok (read s), s) := by
  constructor
  · intro h s hs
    simpa [compound, assign, branch, hs] using (congrFun h s).symm
  · intro h
    funext s
    cases hs : take (read s) with
    | false => simp [compound, assign, branch, hs, h s hs]
    | true => simp [compound, assign, branch, hs]

end GuardedAssignment
