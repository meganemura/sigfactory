/- dom_id, for every record, class, and prefix.

   dom_class gives a text of its own where it gets a prefix, and else the
   name that the model chose, which may be any value. dom_id puts what
   dom_class gives into a text where the record has a key, and else calls
   dom_class with the prefix or "new", so a prefix is always there. -/
namespace Sigfactory.RecordIds

inductive Value where
  | text | other
  deriving DecidableEq

/-- `prefix ? "..." : singular`, where the model chose `name`. -/
def domClass (name : Value) (prefixed : Bool) : Value :=
  if prefixed then .text else name

/-- `prefix || NEW` is there whatever the prefix is, since NEW is. -/
def domId (name : Value) (keyed prefixed : Bool) : Value :=
  if keyed then .text else domClass name (prefixed || true)

theorem dom_id_gives_a_text (name : Value) (keyed prefixed : Bool) : domId name keyed prefixed = .text := by
  cases keyed <;> cases prefixed <;> rfl

/-- dom_class alone gives what the model chose, so it has no type here. -/
theorem dom_class_hands_on_the_name (name : Value) : domClass name false = name := rfl

/-- What the conformance saw: whether the record had a key and the call a
    prefix, with what it gave. -/
def agrees (seen : List (Bool × Bool × Value)) : Bool :=
  !seen.isEmpty && seen.all (fun row => decide (∀ name ∈ [Value.text, Value.other], row.2.2 = domId name row.1 row.2.1))

theorem agrees_sound (seen : List (Bool × Bool × Value)) (h : agrees seen = true) : ∀ row ∈ seen, row.2.2 = .text := by
  simp only [agrees, Bool.and_eq_true, List.all_eq_true, decide_eq_true_eq] at h
  intro row member
  exact (h.2 row member .text (by simp)).trans (dom_id_gives_a_text _ _ _)

end Sigfactory.RecordIds
