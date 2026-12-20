import Lookup

namespace SuperLookup
open Lookup

-- The caller supplies the current occurrence, not just the owner's name.
def target (chain : List Slot) (current : Nat) :=
  resolve (chain.drop (current + 1))

theorem target_iff (chain : List Slot) (current id : Nat) :
    target chain current = some id ↔
      ∃ offset, accepts (chain.drop (current + 1)) offset id = true := by
  exact ⟨complete, fun ⟨_, h⟩ => sound h⟩

-- A fixed per-definition flag describes the continuation to check.
-- None means that a required target was blocked or absent.
variable (calls : Nat → Bool)

def path : List Slot → Option (List Nat)
  | [] | .blocked :: _ => none
  | .miss :: rest => path rest
  | .body id :: rest =>
    if calls id then (path rest).map (id :: ·) else some [id]

theorem head_resolves (chain : List Slot) (id : Nat) (ids : List Nat)
    (h : path calls chain = some (id :: ids)) : resolve chain = some id := by
  induction chain with
  | nil => contradiction
  | cons s rest ih =>
    cases s with
    | blocked => contradiction
    | miss => exact ih h
    | body n =>
      cases c : calls n <;> cases p : path calls rest <;>
        simp [path, c, p] at h <;> simp [resolve, h.1]

theorem next_on_path (chain : List Slot) (current id next : Nat) (ids : List Nat)
    (here : chain.drop current = .body id :: chain.drop (current + 1))
    (h : path calls (chain.drop current) = some (id :: next :: ids)) :
    target chain current = some next := by
  rw [here, path] at h
  split at h
  · cases p : path calls (chain.drop (current + 1)) <;> simp [p] at h
    exact head_resolves calls _ next ids (p.trans (congrArg some h))
  · simp at h

def reads : List Slot → List Slot
  | [] => []
  | .blocked :: _ => [.blocked]
  | .miss :: rest => .miss :: reads rest
  | .body id :: rest => .body id :: (if calls id then reads rest else [])

theorem sufficient (chain : List Slot) : path calls (reads calls chain) = path calls chain := by
  induction chain with
  | nil => rfl
  | cons slot rest ih =>
    cases slot with
    | miss => exact ih
    | blocked => rfl
    | body n => cases c : calls n <;> simp [reads, path, c, ih]

def reuse (old fresh : List Slot) :=
  (path calls old).isSome && reads calls old == reads calls fresh

theorem preserved {old fresh : List Slot} (hit : reuse calls old fresh = true) :
    path calls old = path calls fresh := by
  simp [reuse] at hit
  exact (sufficient calls old).symm.trans ((congrArg (path calls) hit.2).trans (sufficient calls fresh))

theorem invalidate {old fresh : List Slot} (changed : path calls old ≠ path calls fresh) :
    reuse calls old fresh = false := by
  cases h : reuse calls old fresh with
  | false => rfl
  | true => exact False.elim (changed (preserved calls h))

def update (old fresh : List Slot) :=
  if reuse calls old fresh then path calls old else path calls fresh

theorem update_eq (old fresh : List Slot) :
    update calls old fresh = path calls fresh := by
  unfold update
  split
  · next hit => exact preserved calls hit
  · rfl

-- Both chains select the same first body. Only the first visits it twice.
example :
    let callsM := fun n => n == 1
    let old := [Slot.body 1, .miss, .body 1, .body 3]
    let fresh := [Slot.body 1, .miss, .body 3]
    resolve old = resolve fresh ∧ path callsM old ≠ path callsM fresh ∧
    reuse callsM old fresh = false := by decide

#print axioms update_eq
#print axioms target_iff
#print axioms next_on_path
#print axioms invalidate
end SuperLookup
