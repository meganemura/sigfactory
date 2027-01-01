namespace Sigfactory.StringExclusion

def excluded (included : Bool) : Bool := !included

theorem opposite (included : Bool) : excluded included ≠ included := by
  cases included <;> decide

def expected := [true, false, true, false].map (fun b => toString (excluded b))

def agrees (seen : List String) (signature : String) :=
  decide (seen = expected ∧ signature = "(untyped string) ?{ (untyped) -> untyped } -> bool")

theorem agrees_sound (seen : List String) (signature : String) (h : agrees seen signature = true) :
    seen = ["false", "true", "false", "true"] ∧ signature = "(untyped string) ?{ (untyped) -> untyped } -> bool" := by
  unfold agrees at h
  exact of_decide_eq_true h

end Sigfactory.StringExclusion
