namespace Preloads

-- A fact can be certified from a view only if it holds in every
-- compatible world. Admissible worlds may already exclude some preloads.
variable {World View : Type}

def certain (see : World → View) (fact : World → Prop) (v : View) : Prop :=
  ∀ w, see w = v → fact w

theorem greatest (see : World → View) (fact : World → Prop) (accept : View → Prop) :
    (∀ w, accept (see w) → fact w) ↔ (∀ v, accept v → certain see fact v) := by
  constructor
  · intro h v hv w hw
    exact h w (hw.symm ▸ hv)
  · intro h w hw
    exact h (see w) hw w rfl

-- The checked file either activates Patch or leaves it inactive.
-- Its preloaded definitions can change the two observations independently.
structure Run where
  active : Bool
  moves : Bool
  replaces : Bool

def stays (r : Run) := !(r.active && r.moves)
def arrayResult (r : Run) := !(r.active && r.replaces)

theorem source_only (active : Bool) :
    (certain Run.active (fun r => stays r = true) active ↔ active = false) ∧
    (certain Run.active (fun r => arrayResult r = true) active ↔ active = false) := by
  constructor
  · constructor
    · intro h
      simpa [stays] using h ⟨active, true, false⟩ rfl
    · intro ha r hr
      simp [stays, hr, ha]
  · constructor
    · intro h
      simpa [arrayResult] using h ⟨active, false, true⟩ rfl
    · intro ha r hr
      simp [arrayResult, hr, ha]

end Preloads
