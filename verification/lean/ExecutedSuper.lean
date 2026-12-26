import OccurrenceResult
namespace Sigfactory.ExecutedSuper
open SuperResult SuperLookup Lookup ControllerRenders

def calls (body : Nat → Body) (env : Env) (id : Nat) :=
  match body id with
  | .terminal _ => false
  | .delegate => true
  | .fallback k => !truthy (env k)

-- Use the evaluator’s induction principle so a fallback gets a recursive
-- hypothesis exactly when its guard fails.
theorem actual (body env slots ids)
    (p : path (calls body env) slots = some ids) :
    run body env slots = eval body env ids := by
  induction slots using run.induct body env generalizing ids <;>
    simp [run, path, calls, *, Option.map] at p ⊢
  all_goals try split at p <;> simp at p
  all_goals subst ids; simp [eval, Option.map, *]

-- Run the edited chain under old values first. The read premise
-- suffices to transport the result even when unvisited slots changed.
theorem transport (body old fresh slots t)
    (done : run body old slots = some t)
    (reads : ∀ k ∈ t.2, old k = fresh k) :
    run body fresh slots = some t := by
  induction slots using run.induct body old generalizing t <;>
    simp [run, *, Option.map] at done ⊢
  all_goals try split at done <;> simp at done
  all_goals first | solve_by_elim | subst t; rw [← reads _ List.mem_cons_self]
  all_goals first | rw [ite_eq_left (by assumption)] | rw [ite_eq_right (by assumption)]
  -- Only a failed fallback reads the tail.
  rename_i ih _ u e
  have tail := ih u e (fun j m => reads j (List.mem_cons_of_mem _ m))
  rw [tail]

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

-- Every successful trace ends in the returned read. All preceding
-- reads are failed || guards, including when the same key occurs twice.
def compatible (old fresh : Env) : List Nat → Bool
  | [] => false
  | [k] => old k == fresh k
  | k :: j :: ks => !truthy (old k) && !truthy (fresh k) && compatible old fresh (j :: ks)

theorem nonempty (body env slots t) (done : run body env slots = some t) :
    t.2 ≠ [] := by
  induction slots using run.induct body env <;>
    simp [run, *, Option.map] at done
  all_goals try split at done <;> simp at done
  all_goals first | subst t; simp | solve_by_elim

theorem compatibleExact (body old fresh slots t)
    (done : run body old slots = some t) :
    compatible old fresh t.2 = true ↔ run body fresh slots = some t := by
  induction slots using run.induct body old generalizing t <;>
    simp [run, *, Option.map_eq_some_iff] at done ⊢
  -- A delegate contributes no read. A terminal contributes just its own.
  case case5 i rest h ih => exact ih t done
  case case4 => subst t; simp [compatible]; exact eq_comm
  -- If the old fallback returned immediately, the trace has length one.
  case case6 i rest k h truth =>
    subst t
    cases f : truthy (fresh k) <;> simp [compatible, Option.map_eq_some_iff]
    · have impossible : run body fresh rest ≠ some (old k, []) := fun m => nonempty _ _ _ _ m rfl
      grind
    · exact eq_comm
  -- A failed guard prefixes a nonempty continuation.
  case case7 i rest k h guard ih =>
    obtain ⟨v, keys, tail, rfl⟩ := done
    have next := ih _ tail
    cases keys with
    | nil => exact absurd rfl (nonempty _ _ _ _ tail)
    | cons j ks =>
      cases f : truthy (fresh k) <;>
        simp [compatible, guard, f, Option.map_eq_some_iff] at next ⊢ <;> grind

#print axioms compatibleExact

theorem changeExact (body old fresh before after ids t)
    (a : path (calls body old) before = some ids)
    (b : path (calls body old) after = some ids)
    (done : run body old before = some t) :
    compatible old fresh t.2 = true ↔ run body fresh after = some t := by
  apply compatibleExact
  rw [actual _ _ _ _ b, ← actual _ _ _ _ a]
  exact done

#print axioms changeExact
end Sigfactory.ExecutedSuper
