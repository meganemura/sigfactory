namespace Sigfactory.YieldRecheck

-- Fixed source, checker and parameter evidence. Entries record rechecking
-- the writer's two possible outputs (no decision, HTTPResponse decision).
structure Table where
  withoutBlockType : Bool
  withBlockType : Bool

def step (t : Table) (old : Bool) :=
  if old then t.withBlockType else t.withoutBlockType

def run (t : Table) (seed : Bool) : Nat → Bool
  | 0 => seed
  | n+1 => step t (run t seed n)

theorem uniqueStable (t : Table) :
    t.withoutBlockType = t.withBlockType ↔
    ∃ b, ∀ seed n, run t seed (n+1) = b := by
  constructor
  · intro h
    refine ⟨t.withBlockType, ?_⟩
    intro seed n
    simp [run, step, h]
  · rintro ⟨b, h⟩
    exact (h false 0).trans (h true 0).symm

-- An idempotent transition can still preserve a stale decision.
example : let t : Table := ⟨false, true⟩
          (∀ b, step t (step t b) = step t b) ∧ run t false 1 ≠ run t true 1 := by
  constructor
  · intro b; cases b <;> rfl
  · decide

#print axioms uniqueStable
end Sigfactory.YieldRecheck
