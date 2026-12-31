import Std

namespace Accumulator

variable {Ref Heap : Type}

-- The binding can be reassigned independently of changes to the heap.
structure State (Ref Heap : Type) where
  binding : Ref
  heap : Heap

abbrev Action (Ref Heap : Type) := State Ref Heap → State Ref Heap

def Keeps (p : State Ref Heap → Prop) (step : Action Ref Heap) :=
  ∀ s, p s → p (step s)

theorem sequence_keeps (p : State Ref Heap → Prop) (steps : List (Action Ref Heap))
    (each : ∀ step ∈ steps, Keeps p step) (s) (initial : p s) :
    p (steps.foldl (fun t f => f t) s) := by
  induction steps generalizing s with
  | nil => exact initial
  | cons f fs ih =>
    exact ih (fun g h => each g (by simp [h])) (f s) (each f (by simp) s initial)

-- A finite trace ends where the method reads its result binding.
theorem returns_input (steps : List (Action Ref Heap)) (s : State Ref Heap)
    (stable : ∀ f ∈ steps, ∀ t, (f t).binding = t.binding) :
    (steps.foldl (fun t f => f t) s).binding = s.binding := by
  apply sequence_keeps (fun t => t.binding = s.binding) steps _ s rfl
  intro f hf t ht
  exact (stable f hf t).trans ht

theorem returns_typed (steps : List (Action Ref Heap)) (s : State Ref Heap)
    (typed : Heap → Ref → Prop) (initial : typed s.heap s.binding)
    (stable : ∀ f ∈ steps, ∀ t, (f t).binding = t.binding)
    (preserves : ∀ f ∈ steps, ∀ t, typed t.heap s.binding → typed (f t).heap s.binding) :
    let final := steps.foldl (fun t f => f t) s
    typed final.heap final.binding := by
  dsimp
  rw [returns_input steps s stable]
  exact sequence_keeps (fun t => typed t.heap s.binding) steps preserves s initial

-- A reset may recover an invariant lost earlier in the trace.
theorem after_reset (before after : List (Action Ref Heap)) (reset : Action Ref Heap)
    (p : State Ref Heap → Prop) (restores : ∀ t, p (reset t))
    (each : ∀ f ∈ after, Keeps p f) (s : State Ref Heap) :
    p ((before ++ reset :: after).foldl (fun t f => f t) s) := by
  rw [List.foldl_append, List.foldl_cons]
  exact sequence_keeps p after each _ (restores _)

def appendBad (s : State Unit (List Bool)) := { s with heap := false :: s.heap }

example : ∃ s, (appendBad s).binding = s.binding ∧
    (∀ b ∈ s.heap, b = true) ∧ ¬ (∀ b ∈ (appendBad s).heap, b = true) := by
  exact ⟨⟨(), []⟩, by simp [appendBad]⟩

end Accumulator
