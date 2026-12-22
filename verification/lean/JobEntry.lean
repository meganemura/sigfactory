import RestReceiver
namespace Sigfactory.JobEntry
open RestReceiver

-- A resolved target is the implementation reached, including inherited calls.
-- None means any implementation. Unknown arguments must block affected targets.
structure Route where
  target : Option Nat
  args : Option (List Nat)

def hits (job : Nat) (r : Route) := r.target.isNone || r.target == some job
def relevant (job : Nat) (rows : List Route) := rows.filter (hits job)
def calls (job : Nat) (rows : List Route) := (relevant job rows).filterMap Route.args
def closed (job : Nat) (rows : List Route) :=
  (relevant job rows).all fun r => r.args.isSome

theorem covered (job rows) (ok : closed job rows = true)
    (r : Route) (mem : r ∈ rows) (hit : hits job r = true)
    (sent : List Nat) (faithful : ∀ a, r.args = some a → a = sent) :
    sent ∈ calls job rows := by
  have h : r ∈ relevant job rows := List.mem_filter.mpr ⟨mem, hit⟩
  have known := List.all_eq_true.mp ok r h
  cases e : r.args with
  | none => simp [e] at known
  | some a => exact List.mem_filterMap.mpr ⟨r, h, by rw [e, faithful a e]⟩

theorem read (job rows) (ok : closed job rows = true)
    (r : Route) (mem : r ∈ rows) (hit : hits job r = true)
    (sent : List Nat) (faithful : ∀ a, r.args = some a → a = sent)
    (allowed received) (delivery : delivered allowed sent received)
    (snapshots : List (List Nat))
    (stable : ∀ xs ∈ snapshots, xs ⊆ capture ⟨0,0,true,0⟩ received)
    (x) (visit : x ∈ YieldSource.scan 0 snapshots) :
    x ∈ candidates ⟨0,0,true,0⟩ allowed (calls job rows) :=
  jobRead _ _ _ _ _ (covered job rows ok r mem hit sent faithful) delivery snapshots stable x visit

example : closed 1 [⟨some 2, none⟩, ⟨some 1, some [3]⟩] = true := by decide
example : closed 1 [⟨none, none⟩] = false := by decide
example : closed 1 [⟨some 1, none⟩] = false := by decide
-- Closure alone can be vacuous. Require a nonempty candidate union for emission.
def ready (job rows allowed) := closed job rows &&
  !(candidates ⟨0,0,true,0⟩ allowed (calls job rows)).isEmpty

example : ready 1 [] (fun t => [t]) = false := by decide
example : ready 1 [⟨some 1, some []⟩] (fun t => [t]) = false := by decide
example : ready 1 [⟨none, some [3]⟩] (fun t => [t]) = true := by decide
#print axioms read
end Sigfactory.JobEntry
