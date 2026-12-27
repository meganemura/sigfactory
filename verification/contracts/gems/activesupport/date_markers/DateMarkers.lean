namespace Sigfactory.DateMarkers

/-- Each reviewed definition has a single literal and reads no state. -/
def marker (_receiver : α) : Bool := true

theorem independent (a : α) (b : β) : marker a = marker b := rfl

def names : List String := ["Date#acts_like_date?", "DateTime#acts_like_date?",
  "DateTime#acts_like_time?", "Time#acts_like_time?", "ActiveSupport::TimeWithZone#acts_like_time?"]

def agrees (rows : List (String × Bool)) : Bool :=
  rows.length == names.length && names.all (fun name => rows.contains (name, marker name))

theorem agrees_sound (rows : List (String × Bool)) (h : agrees rows = true) :
    ∀ name ∈ names, (name, true) ∈ rows := by
  simp only [agrees, Bool.and_eq_true, List.all_eq_true, List.contains_iff_mem, marker] at h
  exact h.2

end Sigfactory.DateMarkers
