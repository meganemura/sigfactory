import MemoIdentity

namespace MemoMutation
open MemoIdentity Truthiness

-- One mutable natural-valued field. All references are already live.
abbrev Heap := Value → Nat
abbrev Write := Read × Nat
abbrev Side := Read → Value

def execute (side : Side) (heap : Heap) : List Write → Heap
  | [] => heap
  | (ref, n) :: more =>
    execute side (fun key => if side ref = key then n else heap key) more

-- Search newest first. An explicit zero is distinct from no write.
def latest (side : Side) (target : Read) : List Write → Option Nat
  | [] => none
  | (ref, n) :: more =>
    if side ref = side target then some n else latest side target more

theorem lookup (side : Side) (target : Read) (ws : List Write) (heap : Heap) :
    execute side heap ws (side target) =
      (latest side target ws.reverse).getD (heap (side target)) := by
  rw [← List.reverse_reverse ws]
  generalize ws.reverse = rev
  induction rev with
  | nil => rfl
  | cons w ws ih =>
    have append (xs : List Write) (h : Heap) :
        execute side h (xs ++ [w]) = execute side (execute side h xs) [w] := by
      induction xs generalizing h with
      | nil => rfl
      | cons a xs rec => exact rec _
    rw [List.reverse_cons, append]
    simp only [List.reverse_reverse] at ih
    rcases w with ⟨ref, n⟩
    by_cases eq : side ref = side target <;>
      simp [execute, latest, eq, ih]

def observed (side : Side) (initial : Nat) (target : Read) (ws : List Write) :=
  (latest side target ws.reverse).getD initial

theorem probe (x y : Read) (initial n : Nat) :
    observed Read.before initial y [(x,n)] ≠ observed Read.afterEdit initial y [(x,n)] ↔
      changed x y = true ∧ n ≠ initial := by
  by_cases a : x.before = y.before <;> by_cases b : x.afterEdit = y.afterEdit <;>
    simp [observed, latest, changed, a, b] <;> exact ne_comm

-- No sequence of aligned writes via these references distinguishes
-- the final read iff no retained reference changes alias status with it.
theorem contexts (refs : List Read) (target : Read) (initial : Nat) :
    (∀ ws : List Write, (∀ w ∈ ws, w.1 ∈ refs) →
      observed Read.before initial target ws = observed Read.afterEdit initial target ws) ↔
    ∀ x ∈ refs, changed x target = false := by
  constructor
  · intro all x hx
    cases h : changed x target with
    | false => rfl
    | true =>
      have neq := (probe x target initial (initial+1)).mpr ⟨h, by omega⟩
      exact False.elim (neq (all _ (by simpa using hx)))
  · intro same ws valid
    unfold observed
    suffices ∀ xs : List Write, (∀ w ∈ xs, w.1 ∈ refs) →
        latest Read.before target xs = latest Read.afterEdit target xs by
      rw [this ws.reverse (by simpa using valid)]
    intro xs
    induction xs with
    | nil => intro _; rfl
    | cons w xs ih =>
      intro ok
      obtain ⟨x,n⟩ := w
      have eq := same x (ok (x,n) (by simp))
      have tail := ih (fun w hw => ok w (List.mem_cons_of_mem _ hw))
      by_cases a : x.before = target.before <;> by_cases b : x.afterEdit = target.afterEdit <;>
        simp_all [changed, latest]

#print axioms lookup
#print axioms probe
#print axioms contexts
end MemoMutation
