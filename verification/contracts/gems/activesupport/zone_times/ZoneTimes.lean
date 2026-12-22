/- The zone Time.zone gives, for every application.

   Time.zone= writes what find_zone! gives for its argument: a zone, or
   the nil or the false it was handed. Time.zone gives the written value
   where it is truthy, and the default otherwise. So with a zone for the
   default, Time.zone is a zone after any writes (`zone_is_a_zone`), and
   Time.current takes the branch that asks a zone for its time
   (`current_is_in_a_zone`). Ruby decodes the observations of one run. -/
namespace Sigfactory.ZoneTimes

/-- What find_zone! gives: a zone by its name, or the falsy value. -/
inductive Value where
  | zone (name : String)
  | nil
  | false
  deriving DecidableEq, Repr

/-- The value where it is truthy in Ruby, as a zone's name. -/
def Value.truthy : Value → Option String
  | .zone name => some name
  | _ => none

/-- `state[:time_zone] || zone_default`, with no value where none was written. -/
def zone (default : Value) (written : Option Value) : Value :=
  match written.bind Value.truthy with
  | some name => .zone name
  | none => default

/-- The last of the writes, as the state keeps it. -/
def after (writes : List Value) : Option Value := writes.getLast?

theorem zone_is_a_zone (name : String) (writes : List Value) :
    ∃ found, zone (.zone name) (after writes) = .zone found := by
  unfold zone
  split
  · exact ⟨_, rfl⟩
  · exact ⟨name, rfl⟩

/-- Time.current's test of Time.zone holds, so it gives the zone's now. -/
theorem current_is_in_a_zone (name : String) (writes : List Value) :
    (zone (.zone name) (after writes)).truthy.isSome = true := by
  obtain ⟨found, h⟩ := zone_is_a_zone name writes
  rw [h]; rfl

/-- What the conformance saw: the setting it wrote and the zone it read. -/
def agrees (default : String) (seen : List (Option Value × String)) : Bool :=
  !seen.isEmpty && seen.all (fun row => zone (.zone default) row.1 == .zone row.2)

theorem agrees_sound (default : String) (seen : List (Option Value × String)) (h : agrees default seen = true) :
    ∀ row ∈ seen, zone (.zone default) row.1 = .zone row.2 := by
  simp only [agrees, Bool.and_eq_true, List.all_eq_true, beq_iff_eq] at h
  exact h.2

end Sigfactory.ZoneTimes
