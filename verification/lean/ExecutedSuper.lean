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

-- Every successful trace ends in the returned read. All preceding
-- reads are failed || guards, including when the same key occurs twice.
def compatible (old fresh : Env) : List Nat → Bool
  | [] => false
  | [k] => old k == fresh k
  | k :: j :: ks => !truthy (old k) && !truthy (fresh k) && compatible old fresh (j :: ks)

theorem nonempty (body env slots t) (done : run body env slots = some t) :
    t.2 ≠ [] := by
  induction slots with
  | nil => contradiction
  | cons s rest ih =>
    cases s with
    | blocked => contradiction
    | miss => exact ih done
    | body i =>
      cases h : body i with
      | delegate => exact ih (by simpa [run,h] using done)
      | terminal k => simp [run,h] at done; subst t; simp
      | fallback k =>
        cases g : truthy (env k) <;> cases e : run body env rest <;>
          simp [run,h,g,e] at done <;> subst t <;> simp

theorem compatibleExact (body old fresh slots t)
    (done : run body old slots = some t) :
    compatible old fresh t.2 = true ↔ run body fresh slots = some t := by
  induction slots generalizing t with
  | nil => contradiction
  | cons s rest ih =>
    cases s with
    | blocked => contradiction
    | miss => exact ih _ done
    | body i =>
      cases h : body i with
      | delegate =>
        simpa [run,h] using ih t (by simpa [run,h] using done)
      | terminal k =>
        simp [run,h] at done
        subst t
        simp [compatible,run,h] <;> exact eq_comm
      | fallback k =>
        cases g : truthy (old k)
        · cases e : run body old rest with
          | none => simp [run,h,g,e] at done
          | some u =>
            simp [run,h,g,e] at done
            subst t
            obtain ⟨v, _ | ⟨j,ks⟩⟩ := u
            · exact absurd rfl (nonempty _ _ _ _ e)
            have tail := ih _ e
            cases f : truthy (fresh k) <;>
              simp [compatible,run,h,g,f,Option.map_eq_some_iff] at tail ⊢
            grind
        · simp [run,h,g] at done
          subst t
          cases f : truthy (fresh k)
          · cases e : run body fresh rest with
            | none => simp [compatible,run,h,f,e]; grind
            | some u =>
              have ne := nonempty _ _ _ _ e
              simp [compatible,run,h,f,e,ne]
              grind
          · simp [compatible,run,h,f] <;> exact eq_comm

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
