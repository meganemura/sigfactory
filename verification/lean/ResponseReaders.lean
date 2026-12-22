namespace Sigfactory.ResponseReaders

-- Outer none means an absent receiver. Inner none means a nil reader.
abbrev Observation (V : Type) := Option (Option V)

def accepts {V : Type} (base : V → Prop) (optional : Bool) : Observation V → Prop
  | none => False
  | some none => optional = true
  | some (some v) => base v

-- Two declarations of the same zero-argument reader. The rightmost
-- declaration determines nullability in the tested checker fragment.
def selected (overlayLast : Bool) := if overlayLast then true else false

theorem order {V : Type} (base : V → Prop) (last : Bool) :
    (∀ o, accepts base true o → accepts base (selected last) o) ↔ last = true := by
  constructor
  · intro h
    simpa [accepts, selected] using h (some none) rfl
  · intro h
    subst last
    exact fun _ x => x

-- A transition may change the reader value. Either postcondition must
-- be valid independently. A save call need not succeed.
theorem afterSave {V : Type} (base : V → Prop) (o : Observation V)
    (post : accepts base false o ∨ accepts base true o) :
    accepts base (selected true) o := by
  cases o with
  | none => simp [accepts] at post
  | some v => cases v <;> simp_all [accepts, selected]

theorem absent {V : Type} (base : V → Prop) (last : Bool) :
    ¬ accepts base (selected last) none := by simp [accepts]

#print axioms order
#print axioms afterSave
end Sigfactory.ResponseReaders
