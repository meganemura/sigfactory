namespace Sigfactory.ChannelRejection

/-- An instance variable assignment stores its right side and returns it. -/
def assign {α : Type} (_old : α) (rhs : Bool) : Bool × Bool := (rhs, rhs)

theorem rejects {α : Type} (old : α) : assign old true = (true, true) := rfl

def agrees (seen : List String) (signature : String) : Bool :=
  seen == List.replicate 3 (toString (assign () true).2) &&
  signature == "() ?{ (untyped) -> untyped } -> true"

theorem agrees_sound (seen : List String) (signature : String)
    (h : agrees seen signature = true) :
    seen = ["true", "true", "true"] ∧ signature = "() ?{ (untyped) -> untyped } -> true" := by
  simp only [agrees, Bool.and_eq_true, beq_iff_eq] at h
  exact h

end Sigfactory.ChannelRejection
