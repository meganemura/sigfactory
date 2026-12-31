import Std

namespace EarlyReturns

variable {S V E : Type}

abbrev Action (S V E : Type) := S → Except E V × S

structure Guard (S V E : Type) where
  test : Action S Bool E
  onTrue : Bool
  answer : Action S V E

-- A guard statement either exits the method or falls through with new state.
def statement (g : Guard S V E) (s : S) : Option (Except E V) × S :=
  match g.test s with
  | (.error e, t) => (some (.error e), t)
  | (.ok b, t) =>
    if b = g.onTrue then
      let (v, u) := g.answer t
      (some v, u)
    else (none, t)

def run (tail : Action S V E) : List (Guard S V E) → Action S V E
  | [], s => tail s
  | g :: gs, s =>
    match statement g s with
    | (some v, t) => (v, t)
    | (none, t) => run tail gs t

def branch (g : Guard S V E) (rest : Action S V E) : Action S V E :=
  fun s => match g.test s with
    | (.error e, t) => (.error e, t)
    | (.ok b, t) => (if b = g.onTrue then g.answer else rest) t

theorem lower (tail : Action S V E) (gs : List (Guard S V E)) :
    run tail gs = gs.foldr branch tail := by
  induction gs with
  | nil => rfl
  | cons g gs ih =>
    funext s
    obtain ⟨v,t,h⟩ : ∃ v t, g.test s = (v,t) := ⟨(g.test s).1, (g.test s).2, rfl⟩
    cases v with
    | error => simp [run, statement, branch, h]
    | ok b =>
      by_cases e : b = g.onTrue
      · cases a : g.answer t
        simp [run, statement, branch, h, e, a]
      · simp [run, statement, branch, h, e, ih]

def Covers (p : V → Prop) (a : Action S V E) :=
  ∀ s v t, a s = (.ok v, t) → p v

theorem covered (p : V → Prop) (tail : Action S V E) (gs : List (Guard S V E))
    (last : Covers p tail) (arms : ∀ g ∈ gs, Covers p g.answer) :
    Covers p (run tail gs) := by
  rw [lower]
  induction gs with
  | nil => exact last
  | cons g gs ih =>
    intro s v t h
    simp only [List.foldr_cons, branch] at h
    split at h
    · cases h
    · split at h
      · exact arms g (by simp) _ _ _ h
      · exact ih (fun x hx => arms x (by simp [hx])) _ _ _ h

end EarlyReturns
