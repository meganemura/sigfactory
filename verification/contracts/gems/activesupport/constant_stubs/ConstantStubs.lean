namespace Sigfactory.ConstantStubs

/-- Ruby discards the normal result of either ensure clause. -/
def ensured {α β : Type} (value : α) (_cleanup : β) := value

def stub {α β γ : Type} (existsFlag : Bool) (value : α) (restore : β) (remove : γ) :=
  if existsFlag then ensured value restore else ensured value remove

theorem preserves {α β γ : Type} (flag : Bool) (value : α) (before : β) (temporary : γ) :
    stub flag value before temporary = value := by
  cases flag <;> rfl

def expected (flag : Bool) := List.replicate 3 (stub flag "same" "old" "new")

def agrees (restore remove : List String) (signature : String) :=
  decide (restore = expected true ∧ remove = expected false ∧
    signature = "[A] (untyped, untyped, untyped, ?exists: untyped) ?{ () -> A } -> A")

theorem agrees_sound (restore remove : List String) (signature : String)
    (h : agrees restore remove signature = true) :
    restore = List.replicate 3 "same" ∧ remove = List.replicate 3 "same" := by
  simp only [agrees, decide_eq_true_eq, expected, preserves] at h
  exact ⟨h.1, h.2.1⟩

end Sigfactory.ConstantStubs
