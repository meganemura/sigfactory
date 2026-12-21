import YieldGuard
namespace Sigfactory.YieldRelay
open YieldSource YieldOutput YieldGuard

-- Here .emit means one invocation of the producer. Each invocation
-- supplies its own finite trace, possibly empty or interrupted.
def relay (present : Bool) (body : Body) (chunks : List (List Nat)) :=
  (chunks.take (attempts present body 0)).flatten

theorem universal (body : Body) :
    quiet body true = true ↔ ∀ chunks, relay false body chunks = [] := by
  constructor
  · intro h chunks
    simp [relay, (YieldGuard.exact body 0).mp h]
  · intro h
    apply (YieldGuard.exact body 0).mpr
    specialize h [[0]]
    cases e : attempts false body 0 with
    | zero => rfl
    | succ n => simp [relay, e] at h

theorem checkedRelay (body : Body) (producer : List Nat) (c : Contract)
    (ok : check producer (quiet body true) (some c) = true)
    (present : Bool) (allowed : c.required = true → present = true)
    (chunks : List (List Nat)) (typed : ∀ xs ∈ chunks, ∀ x ∈ xs, x ∈ producer) :
    safe present c (relay present body chunks) := by
  simp only [check, Bool.and_eq_true, Bool.or_eq_true, List.all_eq_true, List.contains_iff_mem] at ok
  cases present with
  | false =>
    exact (universal body).mp (ok.1.1.resolve_left (by intro req; cases allowed req)) chunks
  | true =>
    simp only [safe, ite_true, relay, List.mem_flatten]
    rintro x ⟨xs, mem, hx⟩
    exact ok.2 _ (typed xs (List.mem_of_mem_take mem) x hx)

theorem arrayRelay (body : Body) (producer : List Nat) (c : Contract)
    (ok : check producer (quiet body true) (some c) = true)
    (present : Bool) (allowed : c.required = true → present = true)
    (runs : List (List (List Nat)))
    (inv : ∀ run ∈ runs, ∀ xs ∈ run, ∀ x ∈ xs, x ∈ producer) :
    safe present c (relay present body (runs.map (scan 0))) := by
  apply checkedRelay _ _ _ ok _ allowed
  intro xs mem
  obtain ⟨run, hr, rfl⟩ := List.mem_map.mp mem
  exact scan_safe _ _ _ (inv run hr)

#print axioms universal
theorem tapRelay (body : Body) (producer : List Nat) (c : Contract)
    (ok : check producer (quiet body true) (some c) = true)
    (present : Bool) (allowed : c.required = true → present = true)
    (receivers : List Nat) (inv : ∀ x ∈ receivers, x ∈ producer) :
    safe present c (relay present body (receivers.map tap)) := by
  apply checkedRelay _ _ _ ok _ allowed
  intro xs mem
  obtain ⟨x, hx, rfl⟩ := List.mem_map.mp mem
  exact tap_safe _ _ (inv x hx)

#print axioms tapRelay
#print axioms arrayRelay
end Sigfactory.YieldRelay
