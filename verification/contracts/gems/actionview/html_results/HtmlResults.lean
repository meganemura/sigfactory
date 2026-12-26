/- What Action View's helpers that build HTML give when they return, for
   every list of such helpers and every application.

   A helper's body is known here by how it can end. It ends with
   html_safe on a String (`safe`), with what a call of a helper of the
   list gives (`call`), with something added to a value (`plus`), with
   one of two ends (`either`), or with a value the list says nothing of
   (`free`), as tag with no name does. Adding to a buffer gives a buffer,
   and adding to any other value may give anything. A body that raises, or
   that never ends, gives nothing.

   `safe` takes it that the String answers html_safe with Active Support's
   own body. That no class gives another one is asked in the app, and not
   shown here.

   `clean_gives_a_buffer`: where no body of the list has a free end,
   whatever a call gives is a buffer. `a_free_end_breaks_it` shows that
   the condition cannot be dropped. Ruby writes the ends of the reviewed
   bodies, and Lean decides that they are clean. -/
namespace Sigfactory.HtmlResults

/-- What a call gave, as far as the types tell values apart. -/
inductive Value where
  | buffer
  | builder
  | other
  deriving DecidableEq

/-- How a body can end. A method is its place in the list. -/
inductive End where
  | safe
  | call (method : Nat)
  | plus (receiver : End)
  | either (left right : End)
  | free
  deriving DecidableEq

/-- What a body with the end may give, where `bodies` are the ends of the
    list. -/
inductive Gives (bodies : List End) : End → Value → Prop where
  | safe : Gives bodies .safe .buffer
  | call {method : Nat} {body : End} {value : Value} :
      bodies[method]? = some body → Gives bodies body value → Gives bodies (.call method) value
  | plus {receiver : End} : Gives bodies receiver .buffer → Gives bodies (.plus receiver) .buffer
  | plusOther {receiver : End} {held value : Value} :
      Gives bodies receiver held → held ≠ .buffer → Gives bodies (.plus receiver) value
  | left {left right : End} {value : Value} : Gives bodies left value → Gives bodies (.either left right) value
  | right {left right : End} {value : Value} : Gives bodies right value → Gives bodies (.either left right) value
  | free {value : Value} : Gives bodies .free value

/-- The end holds no free one. -/
def clean : End → Bool
  | .safe => true
  | .call _ => true
  | .plus receiver => clean receiver
  | .either left right => clean left && clean right
  | .free => false

theorem clean_gives_a_buffer {bodies : List End} (all : bodies.all clean = true) {body : End} {value : Value}
    (given : Gives bodies body value) (shown : clean body = true) : value = .buffer := by
  induction given with
  | safe => rfl
  | call held _ ih => exact ih (List.all_eq_true.mp all _ (List.mem_of_getElem? held))
  | plus _ _ => rfl
  | plusOther _ differs ih => exact absurd (ih shown) differs
  | left _ ih =>
    simp only [clean, Bool.and_eq_true] at shown
    exact ih shown.1
  | right _ ih =>
    simp only [clean, Bool.and_eq_true] at shown
    exact ih shown.2
  | free => simp [clean] at shown

/-- Every call of a method of a clean list that returns gives a buffer. -/
theorem each_helper_gives_a_buffer {bodies : List End} (all : bodies.all clean = true) {method : Nat} {value : Value}
    (given : Gives bodies (.call method) value) : value = .buffer :=
  clean_gives_a_buffer all given rfl

/-- The condition is needed: a helper that calls one with a free end may
    give anything. -/
theorem a_free_end_breaks_it : Gives [.free, .call 0] (.call 1) .other :=
  .call rfl (.call rfl .free)

/-- An app's method that answers the name of a helper is a free end, and
    it reaches each helper whose body calls that name on self. -/
theorem an_answer_ahead_reaches_the_callers :
    Gives [.free, .call 0, .plus (.call 1)] (.call 2) .other :=
  .call rfl (.plusOther (held := .other) (.call rfl (.call rfl .free)) (by decide))

/-- What Ruby hands over on one run: the ends of the reviewed bodies,
    what the calls of the conformance gave, and what tag with no name
    gave. -/
def agrees (bodies : List End) (seen : List Value) (unnamed : Value) : Bool :=
  bodies.all clean && !bodies.isEmpty && seen.all (fun given => decide (given = .buffer)) && decide (unnamed = .builder)

/-- A body that can end with another value is refused, whatever the calls
    of one run gave. -/
theorem agrees_refuses_a_free_end (seen : List Value) (unnamed : Value) : agrees [.safe, .either (.call 0) .free] seen unnamed = false := by
  simp [agrees, clean]

theorem agrees_sound {bodies : List End} {seen : List Value} {unnamed : Value} (h : agrees bodies seen unnamed = true) :
    (∀ method value, Gives bodies (.call method) value → value = .buffer) ∧ (∀ given ∈ seen, given = .buffer) ∧ unnamed = .builder := by
  simp only [agrees, Bool.and_eq_true, decide_eq_true_eq] at h
  obtain ⟨⟨⟨all, _⟩, held⟩, last⟩ := h
  refine ⟨fun _ _ given => each_helper_gives_a_buffer all given, ?_, last⟩
  simpa [List.all_eq_true] using held

end Sigfactory.HtmlResults
