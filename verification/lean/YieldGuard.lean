import YieldOutput
namespace Sigfactory.YieldGuard
open YieldSource YieldOutput

inductive Body where
  | skip | stop | emit
  | branch (yes no : Body)
  | seq (first rest : Body)

-- Potential yield attempts under normal continuation. With no block,
-- Ruby stops on the first attempt, so only emptiness matters there.
def attempts (present : Bool) : Body → Nat → Nat
  | .skip, k => k
  | .stop, _ => 0
  | .emit, k => k + 1
  | .branch yes no, k => if present then attempts present yes k else attempts present no k
  | .seq first rest, k => attempts present first (attempts present rest k)

def quiet : Body → Bool → Bool
  | .skip, k => k
  | .stop, _ => true
  | .emit, _ => false
  | .branch _ no, k => quiet no k
  | .seq first rest, k => quiet first (quiet rest k)

theorem exact (body : Body) (k : Nat) :
    quiet body (k == 0) = true ↔ attempts false body k = 0 := by
  induction body generalizing k with
  | seq first rest ih ir =>
    have eq : quiet rest (k == 0) = (attempts false rest k == 0) := by
      apply Bool.eq_iff_iff.mpr
      simpa using ir k
    rw [quiet, eq, ih, attempts]
  | branch yes no iy ino => simpa [quiet, attempts] using ino k
  | skip | stop | emit => simp [quiet, attempts]

theorem guarded (body : Body) (producer : List Nat) (c : Contract)
    (ok : check producer (quiet body true) (some c) = true)
    (present : Bool) (allowed : c.required = true → present = true)
    (slot : Nat) (sites : List (Site Nat))
    (bound : sites.length ≤ attempts present body 0)
    (origin : ∀ s ∈ sites, s.incoming ∈ producer)
    (stable : ∀ s ∈ sites, s.bindingAtYield slot = s.incoming) :
    safe present c (forward slot sites) := by
  apply checked _ _ _ ok _ allowed _ _ origin stable
  intro q absent
  subst present
  rw [(exact body 0).mp q] at bound
  simpa using bound

#print axioms exact

-- For the single unchanged formal in the reader, build the actual
-- attempted arguments. Block calls are assumed to return normally.
def trace (present : Bool) (x : Nat) : Body → List Nat → List Nat
  | .skip, k => k
  | .stop, _ => []
  | .emit, k => x :: k
  | .branch yes no, k => if present then trace present x yes k else trace present x no k
  | .seq first rest, k => trace present x first (trace present x rest k)

theorem trace_eq (present : Bool) (x : Nat) (body : Body) (n : Nat) :
    trace present x body (List.replicate n x) =
    List.replicate (attempts present body n) x := by
  induction body generalizing n with
  | seq first rest ih ir => rw [trace, ir, ih, attempts]
  | branch yes no iy ino => cases present <;> simp [trace, attempts, iy, ino]
  | skip | stop | emit => simp [trace, attempts, List.replicate_succ]

theorem direct (body : Body) (producer : List Nat) (c : Contract)
    (ok : check producer (quiet body true) (some c) = true)
    (present : Bool) (allowed : c.required = true → present = true)
    (x : Nat) (typed : x ∈ producer) :
    safe present c (trace present x body []) := by
  rw [show ([] : List Nat) = List.replicate 0 x from rfl, trace_eq]
  simp only [check, Bool.and_eq_true, Bool.or_eq_true, List.all_eq_true, List.contains_iff_mem] at ok
  cases present with
  | true =>
    simp only [safe, ite_true]
    intro y hy
    have eq := (List.mem_replicate.mp hy).2
    subst y
    exact ok.2 _ typed
  | false =>
    have q := ok.1.1.resolve_left (by intro req; cases allowed req)
    simp [safe, (exact body 0).mp q]

#print axioms direct
#print axioms guarded
end Sigfactory.YieldGuard
