/- What a helper called on a controller's `helpers` answers, for every list
   of helper modules.

   The view mixes in the modules of the object's own class. Those of a class
   below stand ahead of the ones it takes from the class above. A def of the
   class above runs on objects of both, so a type read from the views of the
   class above holds there where the modules added below answer no name that
   the view answered already. Ruby decodes the observations of one run. -/
namespace Sigfactory.ControllerHelpers

structure Module where
  names : List String
  body : Nat

/-- The body that answers the name: the first module's that has it. -/
def answer (modules : List Module) (name : String) : Option Nat :=
  (modules.find? (fun held => held.names.contains name)).map (·.body)

/-- What the booted app is asked of the modules that a class below adds. -/
def apart (added held : List Module) : Prop :=
  ∀ extra ∈ added, ∀ name ∈ extra.names, answer held name = none

/-- A name that the view of the class above answers has the same body in the
    view of a class below. -/
theorem a_class_below_answers_alike (added held : List Module) (name : String) (body : Nat)
    (gate : apart added held) (above : answer held name = some body) : answer (added ++ held) name = some body := by
  have none_added : added.find? (fun extra => extra.names.contains name) = none := by
    rw [List.find?_eq_none]
    intro extra member holds
    have absent := gate extra member name (by simpa using holds)
    rw [above] at absent
    cases absent
  rw [answer, List.find?_append, none_added]
  exact above

/-- Without the gate the two views differ. -/
theorem without_the_gate_they_may_differ :
    ∃ added held name, answer held name = some 0 ∧ answer (added ++ held) name = some 1 :=
  ⟨[⟨["badge"], 1⟩], [⟨["badge"], 0⟩], "badge", by decide, by decide⟩

/-- The checker `certify` asks: the object, the class, and the class below
    each gave a view, with the helper that the first module holds. -/
def agrees (rows : List (String × String)) (kept : Bool) : Bool :=
  rows == [("ActionView::Base", "own"), ("ActionView::Base", "own"), ("ActionView::Base", "other")] && kept

theorem agrees_sound (rows : List (String × String)) (kept : Bool) (h : agrees rows kept = true) :
    (∀ row ∈ rows, row.1 = "ActionView::Base") ∧ kept = true := by
  simp only [agrees, Bool.and_eq_true, beq_iff_eq] at h
  obtain ⟨rfl, same⟩ := h
  exact ⟨by decide, same⟩

end Sigfactory.ControllerHelpers
