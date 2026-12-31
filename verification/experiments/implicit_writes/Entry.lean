namespace ImplicitWrites

variable {S : Type}

-- A false flag means abrupt exit, with the current state retained.
abbrev Action (S : Type) := S → Bool × S

def start (body : Action S) : List (Option (Action S)) → Action S
  | [], s => body s
  | none :: rest, s => start body rest s
  | some init :: rest, s =>
    let (ok, t) := init s
    if ok then start body rest t else (false, t)

-- The exception is fixed. A test evaluates one class expression and
-- matches it. None means the test itself raised.
abbrev Test (S : Type) := S → Option Bool × S

def rescue (bind handler : Action S) : List (Test S) → Action S
  | [], s => (false, s)
  | test :: rest, s =>
    match test s with
    | (none, t) => (false, t)
    | (some false, t) => rescue bind handler rest t
    | (some true, t) =>
      let (ok, u) := bind t
      if ok then handler u else (false, u)

def keeps (I : S → Prop) {A : Type} (f : S → A × S) := ∀ s, I s → I (f s).2

theorem entry_safe (I : S → Prop) (body : Action S) (args : List (Option (Action S)))
    (hb : keeps I body) (ha : ∀ a, some a ∈ args → keeps I a) :
    keeps I (start body args) := by
  induction args with
  | nil => exact hb
  | cons a rest ih =>
    have tail := ih (fun b h => ha b (by simp [h]))
    cases a with
    | none => exact tail
    | some init =>
      intro s hs
      have ht := ha init (by simp) s hs
      cases he : init s with
      | mk ok t =>
        rw [he] at ht
        cases ok <;> simp [start, he, show I t from ht, tail t ht]

theorem rescue_safe (I : S → Prop) (bind handler : Action S) (tests : List (Test S))
    (hb : keeps I bind) (hh : keeps I handler)
    (ht : ∀ test ∈ tests, keeps I test) :
    keeps I (rescue bind handler tests) := by
  induction tests with
  | nil => exact fun _ h => h
  | cons test rest ih =>
    intro s hs
    have tail := ih (fun a h => ht a (by simp [h]))
    have h := ht test (by simp) s hs
    cases he : test s with
    | mk answer t =>
      rw [he] at h
      have hu := hb t h
      cases hw : bind t with
      | mk ok u =>
        rw [hw] at hu
        cases answer with
        | none => simpa [rescue, he] using h
        | some found =>
          cases found <;> cases ok <;>
            simp [rescue, he, hw, tail t h, show I u from hu, hh u hu]

end ImplicitWrites
