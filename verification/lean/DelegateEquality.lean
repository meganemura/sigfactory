import ArrayReach
namespace Sigfactory.DelegateEquality
open ControllerRenders ArrayReach

inductive Right where
  | string (equal : Bool)
  | foreign (advertises : Bool) (reply : Value)

def delegated : Right → Bool
  | .string _ => false
  | .foreign flag _ => flag

def answer : Right → Bool
  | .string b => b
  | .foreign flag reply => flag && truthy reply

theorem flip (flag : Bool) (x y : Value) :
    answer (.foreign flag x) ≠ answer (.foreign flag y) ↔
      flag = true ∧ truthy x ≠ truthy y := by
  cases flag <;> simp [answer]

def log (r : Nat → Right) (xs : List Step) :=
  (visits (answer ∘ r) xs).map (fun i => (i, delegated (r i)))

theorem reuse (a b : Nat → Right) (xs : List Step)
    (agree : ∀ i ∈ visits (answer ∘ a) xs,
      answer (a i) = answer (b i) ∧ delegated (a i) = delegated (b i)) :
    log a xs = log b xs ∧ outcome (answer ∘ a) xs = outcome (answer ∘ b) xs := by
  obtain ⟨same, exit⟩ := stable (answer ∘ a) (answer ∘ b) xs (fun i hi => (agree i hi).1)
  refine ⟨?_, exit⟩
  unfold log
  rw [← same]
  exact List.map_congr_left (fun i hi => by rw [(agree i hi).2])

#print axioms flip
#print axioms reuse
end Sigfactory.DelegateEquality
