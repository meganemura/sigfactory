import SaveBoundary
import Positionals
import YieldSource

namespace Sigfactory.RestReceiver

-- Already normalized positional input, after Ruby keyword handling.
def capture (s : Shape) (args : List Nat) :=
  (args.drop (s.required + s.optional)).take (args.length - upper s)

theorem exactLength (s : Shape) (args : List Nat) :
    (capture s args).length = args.length - upper s := by
  simp only [capture, List.length_take, List.length_drop, upper, lower]
  omega

theorem atIndex (s : Shape) (args : List Nat) (i : Nat)
    (h : i < args.length - upper s) :
    (capture s args)[i]? = args[s.required + s.optional + i]? := by
  simp [capture, h, List.getElem?_drop]

theorem bound (s : Shape) (args : List Nat) (rest : s.rest = true)
    (arity : lower s ≤ args.length) :
    Accepts s args.length ∧
    args.length = s.required + min s.optional (args.length - lower s) +
      (capture s args).length + s.trailing := by
  refine ⟨(bounds _ _).mpr ⟨arity, Or.inl rest⟩, ?_⟩
  rw [exactLength]
  unfold upper lower at *
  omega

theorem reads (s : Shape) (args : List Nat) (snapshots : List (List Nat))
    (stable : ∀ xs ∈ snapshots, xs ⊆ capture s args) :
    ∀ x ∈ YieldSource.scan 0 snapshots, x ∈ args := by
  apply YieldSource.scan_safe
  intro xs mem x hx
  exact List.mem_of_mem_drop (List.mem_of_mem_take (stable xs mem hx))

#print axioms atIndex
#print axioms bound
#print axioms reads

-- Successful deliveries only. Tags can change on deserialization.
def delivered (allowed : Nat → List Nat) (sent received : List Nat) : Prop :=
  sent.length = received.length ∧
  ∀ i (h : i < received.length), ∃ t, sent[i]? = some t ∧ received[i] ∈ allowed t

def candidates (s : Shape) (allowed : Nat → List Nat) (calls : List (List Nat)) :=
  calls.flatMap fun args => (capture s args).flatMap allowed

theorem jobRead (s : Shape) (allowed calls sent received)
    (site : sent ∈ calls) (ok : delivered allowed sent received)
    (snapshots : List (List Nat))
    (stable : ∀ xs ∈ snapshots, xs ⊆ capture s received)
    (x) (visit : x ∈ YieldSource.scan 0 snapshots) :
    x ∈ candidates s allowed calls := by
  have mem := YieldSource.scan_safe (fun t => t ∈ capture s received) 0 snapshots
    (fun xs h _ ht => stable xs h ht) x visit
  obtain ⟨i, hi, eq⟩ := List.mem_iff_getElem.mp mem
  rw [exactLength] at hi
  have got := (atIndex s received i hi).symm.trans (List.getElem?_eq_some_iff.mpr ⟨_, eq⟩)
  obtain ⟨h, hx⟩ := List.getElem?_eq_some_iff.mp got
  obtain ⟨t, ht, possible⟩ := ok.2 _ h
  rw [hx] at possible
  have src := (atIndex s sent i (by rw [ok.1]; exact hi)).trans ht
  exact List.mem_flatMap.mpr ⟨sent, site, List.mem_flatMap.mpr ⟨t, List.mem_of_getElem? src, possible⟩⟩

#print axioms jobRead

-- One persisted record, fixed model and locator. A tag represents the
-- chosen observation on the loaded row, not Ruby object identity.
def reload (table : Nat → Option Nat) (key : Nat) :=
  (table key).map fun tag => [tag]

theorem reloadSame (before after : Nat → Option Nat) (key : Nat) :
    reload before key = reload after key ↔ before key = after key := by
  unfold reload
  cases before key <;> cases after key <;> simp

theorem reloadedRead (table key tag allowed calls)
    (queued : [key] ∈ calls)
    (loaded : reload table key = some [tag])
    (schema : ∀ k t, table k = some t → t ∈ allowed k)
    (snapshots : List (List Nat))
    (stable : ∀ xs ∈ snapshots, xs ⊆ [tag])
    (x) (visit : x ∈ YieldSource.scan 0 snapshots) :
    x ∈ candidates ⟨0,0,true,0⟩ allowed calls := by
  have hit : table key = some tag := by
    cases h : table key <;> simp [reload, h] at loaded <;> simp [loaded]
  apply jobRead ⟨0,0,true,0⟩ allowed calls [key] [tag] queued _ snapshots stable x visit
  refine ⟨rfl, ?_⟩
  intro i hi
  have zero : i = 0 := by simp at hi; omega
  subst i
  exact ⟨key, rfl, schema key tag hit⟩

#print axioms reloadSame
#print axioms reloadedRead

-- One attempted save, one key, no other writers. A worker pinned to
-- an older snapshot cannot see the commit until it refreshes.
def worker (s : SaveBoundary.State (Option Nat)) (key : Nat)
    (saved committed fresh : Bool) (k : Nat) :=
  if k = key then
    if saved && committed && fresh then (SaveBoundary.save s).stored else s.stored
  else none

theorem visibleDiff (s key saved committed fresh) :
    reload (worker s key saved committed fresh) key ≠
      reload (worker s key saved false true) key ↔
    saved = true ∧ committed = true ∧ fresh = true ∧ s.current ≠ s.stored := by
  rw [ne_eq, reloadSame]
  cases saved <;> cases committed <;> cases fresh <;> simp [worker, SaveBoundary.save]

theorem inserted (s : SaveBoundary.State (Option Nat)) (key saved committed fresh tag)
    (newRow : s.stored = none) (value : s.current = some tag) :
    reload (worker s key saved committed fresh) key = some [tag] ↔
      saved = true ∧ committed = true ∧ fresh = true := by
  cases saved <;> cases committed <;> cases fresh <;>
    simp [reload, worker, SaveBoundary.save, newRow, value]

#print axioms visibleDiff
#print axioms inserted

-- A joined inner rollback is swallowed by Active Record. With a real
-- savepoint, rollback discards that scope's deferred callback.
def committedScopes (separate inner outer : Bool) :=
  (!separate || inner) && outer

def enqueueTrace (defer separate inner outer : Bool) : List Nat :=
  if defer then [0, 0, if committedScopes separate inner outer then 1 else 0]
  else [1, 1, 1]

theorem countDiff (separate inner outer) :
    (enqueueTrace false separate inner outer).getLast? ≠
      (enqueueTrace true separate inner outer).getLast? ↔
    outer = false ∨ (separate = true ∧ inner = false) := by
  cases separate <;> cases inner <;> cases outer <;> decide

theorem queuedInsert (s : SaveBoundary.State (Option Nat)) (key tag saved fresh separate inner outer)
    (newRow : s.stored = none) (value : s.current = some tag)
    (queued : (enqueueTrace true separate inner outer).getLast? = some 1) :
    reload (worker s key saved (committedScopes separate inner outer) fresh) key = some [tag] ↔
      saved = true ∧ fresh = true := by
  rw [inserted _ _ _ _ _ _ newRow value]
  cases h : committedScopes separate inner outer <;> simp [enqueueTrace, h] at queued ⊢

#print axioms countDiff
#print axioms queuedInsert
end Sigfactory.RestReceiver
