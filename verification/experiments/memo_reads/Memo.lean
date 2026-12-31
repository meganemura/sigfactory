import Std

namespace MemoReads

variable {V S O : Type}

-- The first component is the memo slot. The second holds all other state.
-- A successful RHS returns a value to store and the new other state.
def step (truth : V → Bool) (rhs : V × S → V × S) (s : V × S) : V × S :=
  if truth s.1 then s else rhs s

-- Exact condition for a repeated observation, including a pure suffix.
theorem repeat_iff (truth : V → Bool) (rhs : V × S → V × S)
    (observe : V × S → O) (s : V × S) :
    observe (step truth rhs (step truth rhs s)) = observe (step truth rhs s) ↔
      (truth s.1 = false → truth (rhs s).1 = false →
        observe (rhs (rhs s)) = observe (rhs s)) := by
  cases h : truth s.1 <;> cases k : truth (rhs s).1 <;> simp [step, h, k]

-- Reading another unchanged slot is idempotent, even if that slot is falsey.
theorem copy_stable (truth : V → Bool) (other : S → V)
    (observe : V × S → O) (s : V × S) :
    let copy := fun t : V × S => (other t.2, t.2)
    observe (step truth copy (step truth copy s)) = observe (step truth copy s) := by
  exact (repeat_iff _ _ _ _).mpr (fun _ _ => rfl)

-- A direct result that always becomes truthy cannot trigger a second RHS.
theorem cached (truth : V → Bool) (rhs : V × S → V × S)
    (fills : ∀ t, truth t.1 = false → truth (rhs t).1 = true) (s : V × S) :
    step truth rhs (step truth rhs s) = step truth rhs s := by
  apply (repeat_iff truth rhs id s).mpr
  intro h k
  rw [fills s h] at k
  contradiction

-- None represents nil, some false represents Ruby false.
def truthy (x : Option Bool) := x.getD false
def alternate (s : Option Bool × Bool) : Option Bool × Bool :=
  (if s.2 then some true else none, !s.2)

example : let once := step truthy alternate (none, false)
          once.1 = none ∧ (step truthy alternate once).1 = some true := by decide

def flip (s : Option Bool × Unit) : Option Bool × Unit :=
  (if s.1.isNone then some false else none, ())

example : let once := step truthy flip (none, ())
          once.1 = some false ∧ (step truthy flip once).1 = none := by decide

end MemoReads
