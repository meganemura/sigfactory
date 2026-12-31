namespace Interpolation

variable {S V E : Type}

abbrev Part (S V E : Type) := S → Except E V × S
abbrev Convert (S V E : Type) := V → S → Except E Unit × S

-- Observe only state and termination, discarding the accumulated text.
def run (convert : Convert S V E) : List (Part S V E) → S → Except E Unit × S
  | [], s => (.ok (), s)
  | part :: rest, s =>
    match part s with
    | (.error e, t) => (.error e, t)
    | (.ok v, t) =>
      match convert v t with
      | (.error e, u) => (.error e, u)
      | (.ok _, u) => run convert rest u

def ignoreText : Convert S V E := fun _ s => (.ok (), s)

theorem erase_conversion (convert : Convert S V E)
    (clean : ∀ v s, convert v s = (.ok (), s)) (parts : List (Part S V E)) (s : S) :
    run convert parts s = run ignoreText parts s := by
  have eq : convert = ignoreText := funext fun v => funext (clean v)
  rw [eq]

-- A single successful expression can expose any observable conversion.
theorem necessary (convert : Convert S V E)
    (same : ∀ parts s, run convert parts s = run ignoreText parts s) :
    ∀ v s, convert v s = (.ok (), s) := by
  intro v s
  have h := same [fun t => (.ok v, t)] s
  cases hc : convert v s with
  | mk result t =>
    cases result <;> simp [run, ignoreText, hc] at h ⊢ <;> assumption

theorem preserve (I : S → Prop) (convert : Convert S V E)
    (hc : ∀ v s, I s → I (convert v s).2)
    (parts : List (Part S V E))
    (hp : ∀ p ∈ parts, ∀ s, I s → I (p s).2)
    (s : S) (hs : I s) : I (run convert parts s).2 := by
  induction parts generalizing s with
  | nil => exact hs
  | cons p rest ih =>
    have ht := hp p (by simp) s hs
    rw [run]
    cases he : p s with
    | mk result t =>
      rw [he] at ht
      cases result with
      | error => exact ht
      | ok v =>
        have hu := hc v t ht
        simp only
        cases hx : convert v t with
        | mk out u =>
          rw [hx] at hu
          cases out with
          | error => exact hu
          | ok => exact ih (fun a ha => hp a (by simp [ha])) u hu

-- Splitting interpolation into groups keeps the state at the split and
-- avoids evaluating the second group after an abrupt exit.
theorem append (convert : Convert S V E) (left right : List (Part S V E)) (s : S) :
    run convert (left ++ right) s =
      match run convert left s with
      | (.error e, t) => (.error e, t)
      | (.ok _, t) => run convert right t := by
  induction left generalizing s with
  | nil => rfl
  | cons p rest ih =>
    simp only [List.cons_append, run]
    cases h : p s with
    | mk result t =>
      cases result with
      | error => rfl
      | ok v =>
        simp only
        cases hc : convert v t with
        | mk out u =>
          cases out with
          | error => rfl
          | ok => exact ih u

end Interpolation
