import Withdrawal

namespace Sigfactory.RelayWithdrawal
open Withdrawal

-- One replayed derivation per key. Keys include the claimed value.
structure Evidence where
  needs : String → Keys
  rank : String → Nat
  valid : String → Bool

def graph (e : Evidence) : Graph where
  members := []
  byKey := fun _ => []
  -- namedModule encodes mandatory membership even outside the candidate set.
  ahead := fun k => if e.valid k && (e.needs k).all (fun d => decide (e.rank d < e.rank k))
    then (e.needs k).map Ahead.namedModule else [.other]

def Good (e : Evidence) (s : Keys) (k : String) : Prop :=
  e.valid k = true ∧ ∀ d ∈ e.needs k, e.rank d < e.rank k ∧ d ∈ s

theorem closedIff (e s) : Closed (graph e) s ↔ ∀ k ∈ s, Good e s k := by
  unfold Closed Good
  apply forall_congr'
  intro k
  apply forall_congr'
  intro _
  simp only [graph]
  split <;> rename_i h <;>
    simp [Supported, Bool.and_eq_true, List.all_eq_true, List.mem_map, forall_and] at h ⊢ <;>
    grind

inductive Derived (e : Evidence) (s : Keys) : String → Prop
  | step (k) : k ∈ s → e.valid k = true →
      (∀ d ∈ e.needs k, e.rank d < e.rank k) → (∀ d ∈ e.needs k, Derived e s d) → Derived e s k

theorem exactReplay (e s k) : k ∈ run (graph e) s ↔ Derived e s k := by
  obtain ⟨sub, closed, maximal⟩ := correct (graph e) s
  constructor
  · intro mem
    induction k using WellFounded.induction (measure e.rank).wf with
    | h k ih =>
      obtain ⟨valid, deps⟩ := (closedIff _ _).mp closed k mem
      exact .step k (sub mem) valid (fun d hd => (deps d hd).1) fun d hd =>
        ih d (deps d hd).1 (deps d hd).2
  · classical
    intro proof
    let t := s.filter (fun d => decide (Derived e s d))
    have inside (d) (h : Derived e s d) : d ∈ t := by
      apply List.mem_filter.mpr
      exact ⟨by cases h; assumption, decide_eq_true h⟩
    apply maximal t (fun _ h => (List.mem_filter.mp h).1) _ (inside k proof)
    apply (closedIff _ _).mpr
    intro d hd
    have der : Derived e s d := of_decide_eq_true (List.mem_filter.mp hd).2
    cases der with
    | step _ _ valid ranks deps =>
      exact ⟨valid, fun a ha => ⟨ranks a ha, inside a (deps a ha)⟩⟩

#print axioms exactReplay

theorem sound (e : Evidence) (s : Keys) (holds : String → Prop)
    (localRule : ∀ k ∈ s, e.valid k = true → (∀ d ∈ e.needs k, holds d) → holds k)
    (k) (kept : k ∈ run (graph e) s) : holds k := by
  have derivation := (exactReplay e s k).mp kept
  clear kept
  induction derivation with
  | step k mem valid _ _ ih => exact localRule k mem valid ih

private def demo : Evidence where
  needs
    | "result" => ["relay"]
    | "relay" => ["lookup", "callers"]
    | "loop" => ["loop"]
    | _ => []
  rank
    | "result" => 2
    | "relay" => 1
    | _ => 0
  valid := fun _ => true

private def pool := ["result", "relay", "lookup", "callers", "other", "loop"]
#guard run (graph demo) pool == ["result", "relay", "lookup", "callers", "other"]
#guard run (graph {demo with valid := fun k => k != "lookup"}) pool == ["callers", "other"]
#guard run (graph demo) ["result", "relay", "lookup", "other"] == ["lookup", "other"]
#guard run (graph {demo with rank := fun _ => 0}) pool == ["lookup", "callers", "other"]

#print axioms sound
end Sigfactory.RelayWithdrawal
