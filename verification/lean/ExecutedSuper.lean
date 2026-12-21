import OccurrenceResult
namespace Sigfactory.ExecutedSuper
open SuperResult SuperLookup Lookup ControllerRenders

def calls (body : Nat → Body) (env : Env) (id : Nat) :=
  match body id with
  | .terminal _ => false
  | .delegate => true
  | .fallback k => !truthy (env k)

theorem actual (body env slots ids)
    (p : path (calls body env) slots = some ids) :
    run body env slots = eval body env ids := by
  induction slots generalizing ids with
  | nil => contradiction
  | cons s rest ih =>
    cases s with
    | blocked => contradiction
    | miss => exact ih _ p
    | body i =>
      cases h : body i with
      | terminal k =>
        simp [path, calls, h] at p
        subst ids
        simp [run, eval, h]
      | delegate =>
        cases e : path (calls body env) rest <;> simp [path, calls, h, e] at p
        subst ids
        simp [run, eval, h, ih _ e]
      | fallback k =>
        cases g : truthy (env k)
        · cases e : path (calls body env) rest <;> simp [path, calls, h, e, g] at p
          subst ids
          simp [run, eval, h, g, ih _ e]
        · simp [path, calls, h, g] at p
          subst ids
          simp [run, eval, h, g]

-- Run the edited chain under old values first. The read premise
-- suffices to transport the result even when unvisited slots changed.
theorem transport (body old fresh slots t)
    (done : run body old slots = some t)
    (reads : ∀ k ∈ t.2, old k = fresh k) :
    run body fresh slots = some t := by
  induction slots generalizing t with
  | nil => contradiction
  | cons s rest ih =>
    cases s with
    | blocked => contradiction
    | miss => exact ih _ done reads
    | body i =>
      cases h : body i with
      | delegate => simpa [run,h] using ih t (by simpa [run,h] using done) reads
      | terminal k =>
        simp [run,h] at done
        subst t
        simp [run,h, ← reads k (by simp)]
      | fallback k =>
        cases g : truthy (old k)
        · cases e : run body old rest with
          | none => simp [run,h,g,e] at done
          | some u =>
            simp [run,h,g,e] at done
            subst t
            have tail := ih u e (fun j m => reads j (List.mem_cons_of_mem _ m))
            simp [run,h,← reads k (by simp),g,tail]
        · simp [run,h,g] at done
          subst t
          simp [run,h,← reads k (by simp),g]

theorem preserve (body old fresh before after ids t)
    (a : path (calls body old) before = some ids)
    (b : path (calls body old) after = some ids)
    (done : run body old before = some t)
    (reads : ∀ k ∈ t.2, old k = fresh k) :
    run body fresh after = some t := by
  apply transport body old fresh after t _ reads
  rw [actual _ _ _ _ b, ← actual _ _ _ _ a]
  exact done
#print axioms preserve
end Sigfactory.ExecutedSuper
