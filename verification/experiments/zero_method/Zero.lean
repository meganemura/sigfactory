namespace Zero

inductive Target where
  | kernel
  | reader
  | override
  deriving DecidableEq

inductive Result where
  | raised
  | plain
  | callable
  deriving DecidableEq

structure Event where
  target : Target
  result : Result
  writes : Bool
  invoked : Bool
  laterWrites : Bool

def conforms (e : Event) : Prop :=
  (e.target = .kernel → e.result = .raised ∧ e.writes = false) ∧
  (e.target = .reader → e.writes = false) ∧
  (e.invoked = true → e.result = .callable) ∧
  (e.laterWrites = true → e.invoked = true)

theorem noWrite (e : Event) (h : conforms e)
    (checked : e.target = .override → e.writes = false)
    (use : e.result = .callable → e.invoked = true → e.laterWrites = false) :
    e.writes = false ∧ e.laterWrites = false := by
  obtain ⟨core, reader, called, later⟩ := h
  constructor
  · cases k : e.target with
    | kernel => exact (core k).2
    | reader => exact reader k
    | override => exact checked k
  · cases k : e.laterWrites with
    | false => rfl
    | true =>
      have f := use (called (later k)) (later k)
      exact k.symm.trans f

example : ∃ e, conforms e ∧ e.target = .reader ∧ e.laterWrites = true := by
  exact ⟨⟨.reader, .callable, false, true, true⟩, by simp [conforms]⟩

example : ∃ e, conforms e ∧ e.writes = true ∧ e.invoked = false := by
  exact ⟨⟨.override, .plain, true, false, false⟩, by simp [conforms]⟩

-- Neither the ordinary reader nor the arity error discharges receiver effects.
def changed (receiverWrites : Bool) (e : Event) :=
  receiverWrites || e.writes || e.laterWrites

theorem receiverMatters (e : Event) (h : conforms e)
    (checked : e.target = .override → e.writes = false)
    (use : e.result = .callable → e.invoked = true → e.laterWrites = false)
    (receiverWrites : Bool) : changed receiverWrites e = receiverWrites := by
  obtain ⟨now, later⟩ := noWrite e h checked use
  simp [changed, now, later]

end Zero
