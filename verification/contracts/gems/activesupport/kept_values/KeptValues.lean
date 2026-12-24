/- What presence, presence_in, and in? of Active Support give, for every
   application.

   `presence` is `self if present?` and `presence_in` is `in?(other) ? self
   : nil`, so each gives the value itself or nil whatever the test says
   (`presence_keeps`, `presence_in_keeps`). `in?` hands on what the other
   object's own `include?` or `cover?` gives, so its answer is a truth value
   where theirs is (`inside_is_theirs`). Ruby decodes what the conformance
   saw and the written returns of one run. -/
namespace Sigfactory.KeptValues

/-- `self if present?`, for any answer of `present?`. -/
def presence (present : α → Bool) (value : α) : Option α := if present value then some value else none

/-- `in?(other) ? self : nil`. -/
def presenceIn (inside : α → β → Bool) (value : α) (other : β) : Option α := if inside value other then some value else none

/-- `other.include?(self)`, or `other.cover?(self)` for a range. -/
def inside (isRange : β → Bool) (cover includes : β → α → γ) (value : α) (other : β) : γ :=
  if isRange other then cover other value else includes other value

theorem presence_keeps (present : α → Bool) (value : α) :
    presence present value = some value ∨ presence present value = none := by
  unfold presence; split <;> simp

theorem presence_in_keeps (test : α → β → Bool) (value : α) (other : β) :
    presenceIn test value other = some value ∨ presenceIn test value other = none := by
  unfold presenceIn; split <;> simp

theorem inside_is_theirs (P : γ → Prop) (isRange : β → Bool) (cover includes : β → α → γ)
    (hc : ∀ o v, P (cover o v)) (hi : ∀ o v, P (includes o v)) (value : α) (other : β) :
    P (inside isRange cover includes value other) := by
  unfold inside; split
  · exact hc other value
  · exact hi other value

/-- The checker `certify` asks about one run: every value came back as
    itself or as nil, both ways were seen, each of the five kinds told a
    member from another, and the written returns are the value or nil. -/
def agrees (kept : List String) (asked : List (String × (Bool × Bool))) (written : List String) : Bool :=
  kept.all (fun row => row == "self" || row == "nil") && kept.contains "self" && kept.contains "nil" &&
    asked.map (·.1) == ["Array", "Range", "Hash", "Set", "String"] && asked.all (fun row => row.2 == (true, false)) &&
    written == ["self?", "self?"]

theorem agrees_sound (kept : List String) (asked : List (String × (Bool × Bool))) (written : List String)
    (h : agrees kept asked written = true) :
    (∀ row ∈ kept, row = "self" ∨ row = "nil") ∧ written = ["self?", "self?"] := by
  simp only [agrees, Bool.and_eq_true, List.all_eq_true, Bool.or_eq_true, beq_iff_eq] at h
  exact ⟨h.1.1.1.1.1, h.2⟩

end Sigfactory.KeptValues
