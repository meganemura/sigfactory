import CallerRoots
import YieldRecheck

namespace Sigfactory.YieldCycle
open CallerRoots YieldRecheck

-- Slots denote propositions (0: receiver is HTTP, 1: input is Response).
-- Tag 0 marks support, not a Ruby type. Each edge must separately justify
-- a single-premise implication. Multi-premise rules cannot be split.
def cycle : List Edge := [(0,1), (1,0)]

theorem seedRequired (roots : List Fact) (edges facts : List Fact)
    (ok : check roots edges facts [] [] = true) (slot tag : Nat)
    (present : (slot,tag) ∈ facts) : ∃ start, (start,tag) ∈ roots := by
  have h := (exactFlow roots edges facts [] [] ok _).mp present
  generalize eq : (slot,tag) = p at h
  clear present
  induction h generalizing slot with
  | seed m => exact ⟨slot, eq.symm ▸ m⟩
  | @forward a b t edge prev ih =>
    cases eq
    exact ih a rfl

theorem rootless (edges : List Edge) (facts : List Fact)
    (ok : check [] edges facts [] [] = true) : facts = [] := by
  cases facts with
  | nil => rfl
  | cons p rest =>
    obtain ⟨i,t⟩ := p
    obtain ⟨_, h⟩ := seedRequired [] edges _ ok i t (by simp)
    contradiction

-- Closed under propagation, yet unsupported after removal of the seed.
example : closed [] cycle [(0,0),(1,0)] = true ∧
    check [] cycle [(0,0),(1,0)] [] [] = false ∧
    check [(0,0)] cycle [(0,0),(1,0)] [] [] = true := by decide

theorem selfSupport (t : Table) (no : step t false = false) (yes : step t true = true)
    (seed : Bool) (n : Nat) : run t seed n = seed := by
  induction n with
  | zero => rfl
  | succ n ih =>
    rw [run, ih]
    cases seed <;> assumption

#print axioms rootless
#print axioms selfSupport
end Sigfactory.YieldCycle
