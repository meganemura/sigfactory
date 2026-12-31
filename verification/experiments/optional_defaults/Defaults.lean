namespace Defaults

variable {S : Type}

-- State tracks earlier bindings. A supplied argument skips its initializer.
-- None means the initializer failed before the body ran.
abbrev Init (S : Type) := S → Option S

def run : List (Init S) → List Bool → S → Option S
  | [], _, s => some s
  | _ :: _, [], _ => none
  | f :: fs, supplied :: rest, s =>
    (if supplied then some s else f s).bind (run fs rest)

def safe (post : S → Prop) : List (Init S) → S → Prop
  | [], s => post s
  | f :: fs, s =>
    safe post fs s ∧ ∃ t, f s = some t ∧ safe post fs t

def accepts (post : S → Prop) (result : Option S) : Prop :=
  ∃ t, result = some t ∧ post t

theorem all_masks (post : S → Prop) (fs : List (Init S)) (s : S) :
    safe post fs s ↔ ∀ mask : List Bool, mask.length = fs.length →
      accepts post (run fs mask s) := by
  induction fs generalizing s with
  | nil =>
    constructor
    · intro h mask _
      exact ⟨s, rfl, h⟩
    · intro h
      simpa [accepts, run, safe] using h [] rfl
  | cons f fs ih =>
    constructor
    · rintro ⟨skip, t, step, take⟩ mask len
      cases mask with
      | nil => simp at len
      | cons b bs =>
        have eq : bs.length = fs.length := by simpa using len
        cases b
        · simpa [run, step] using (ih t).mp take bs eq
        · simpa [run] using (ih s).mp skip bs eq
    · intro h
      constructor
      · apply (ih s).mpr
        intro bs len
        simpa [run] using h (true :: bs) (by simp [len])
      · cases step : f s with
        | none =>
          have bad := h (false :: List.replicate fs.length true) (by simp)
          simp [run, step, accepts] at bad
        | some t =>
          refine ⟨t, rfl, (ih t).mpr ?_⟩
          intro bs len
          simpa [run, step] using h (false :: bs) (by simp [len])

end Defaults
