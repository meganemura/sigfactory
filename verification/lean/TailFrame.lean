namespace Sigfactory.TailFrame

-- none = absent, some 0 = local bound to nil. State includes any escaping observers.
abbrev Frame := Nat → Option Nat
def put (f : Frame) (key v : Nat) : Frame := fun i => if i = key then some v else f i

def wrapped {S : Type} (eval : Frame → S × Sum Nat Nat) (f : Frame) (key : Nat) :=
  let entry := put f key 0
  let (s, result) := eval entry
  (s, match result with
      | .inl e => Sum.inl e
      | .inr v => Sum.inr ((put entry key v key).getD 0))

theorem safe {S : Type} (eval : Frame → S × Sum Nat Nat) (f : Frame) (key : Nat)
    (reads : List Nat) (away : key ∉ reads)
    (support : ∀ g, (∀ i ∈ reads, f i = g i) → eval f = eval g) :
    wrapped eval f key = eval f := by
  have h := support (put f key 0) (by
    intro i hi
    have ne : i ≠ key := by intro e; subst i; contradiction
    simp [put, ne])
  simp only [wrapped]
  rw [← h]
  rcases eval f with ⟨s, e | v⟩ <;> simp [put]

def inspect (k : Nat) (f : Frame) : Bool × Sum Nat Nat := ((f k).isSome, .inr 1)

theorem visible (f : Frame) (k : Nat) (fresh : f k = none) :
    wrapped (inspect k) f k ≠ inspect k f := by
  simp [wrapped, inspect, fresh, put]

#print axioms safe
#print axioms visible
end Sigfactory.TailFrame
