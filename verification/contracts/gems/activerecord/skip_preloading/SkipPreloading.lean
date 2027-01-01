namespace Sigfactory.SkipPreloading

/-- The final expression reads self after the setter returns. -/
def finish {α β : Type} (receiver : α) (_setterResult : β) := receiver

theorem preserves_receiver {α β : Type} (receiver : α) (result : β) :
    finish receiver result = receiver := rfl

def expected := [finish "self" true, finish "self" true, finish "self" true, finish "delegated" true]

def agrees (seen : List String) (signature : String) :=
  decide (seen = expected ∧ signature = "() ?{ (untyped) -> untyped } -> self")

theorem agrees_sound (seen : List String) (signature : String)
    (h : agrees seen signature = true) :
    seen = ["self", "self", "self", "delegated"] ∧ signature = "() ?{ (untyped) -> untyped } -> self" := by
  unfold agrees at h
  exact of_decide_eq_true h

end Sigfactory.SkipPreloading
