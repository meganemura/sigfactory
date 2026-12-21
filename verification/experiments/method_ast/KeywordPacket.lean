import Rebind
namespace KeywordPacket
open Defaults Constructor

def params (names : List Nat) : Params :=
  ⟨0, [], names.map (fun k => (k, none))⟩

def packet (names : List Nat) (v : Nat → Nat) : Args :=
  ⟨[], names.map (fun k => (k, v k))⟩

theorem find {α : Type} (v : Nat → α) (k : Nat) (names : List Nat) :
    (names.map (fun i => (i, v i))).lookup k =
      if k ∈ names then some (v k) else none := by
  induction names with
  | nil => simp
  | cons i names ih =>
    by_cases h : k = i
    · subst i
      simp
    · simp [List.lookup, h, ih, beq_eq_false_iff_ne.mpr h]

theorem reorder (child parent : List Nat) (v : Nat → Nat)
    (same : ∀ k, k ∈ child ↔ k ∈ parent) :
    bindArgs (params parent) (packet child v) = .ok (packet parent v) := by
  have missing : (params parent).keywords.any
      (fun (k,d) => (value (packet child v).kw k d).isNone) = false := by
    simp [params, packet, List.any_eq_false, value, find, same]
  have extra : (packet child v).kw.any
      (fun (k,_) => (params parent).keywords.lookup k |>.isNone) = false := by
    simp [params, packet, List.any_eq_false, find, same]
  have filled : fill (params parent) (packet child v) = packet parent v := by
    simp [fill, params, packet, List.map_map, Function.comp_def, value]
    intro k hk
    simp [find, same, hk]
  unfold bindArgs
  rw [missing, extra, filled]
  rfl

def current (initial : Nat → Nat) (writes : Nat → List Nat) (k : Nat) :=
  Rebind.finalValue (initial k) (writes k)

def valid (kind : Nat → Tag) (contract : Nat → Ty) (out : Args) :=
  ∀ p ∈ out.kw, kind p.2 ∈ (contract p.1).tags

def check (child parent : List Nat) (kind : Nat → Tag) (contract : Nat → Ty)
    (v : Nat → Nat) :=
  child.all (fun k => parent.contains k) &&
  parent.all (fun k => child.contains k) &&
  parent.all (fun k => (contract k).tags.contains (kind (v k)))

theorem exact (child parent : List Nat) (kind : Nat → Tag) (contract : Nat → Ty)
    (initial : Nat → Nat) (writes : Nat → List Nat) :
    check child parent kind contract (current initial writes) = true ↔
    (∀ k, k ∈ child ↔ k ∈ parent) ∧
    ∃ out, bindArgs (params parent) (packet child (current initial writes)) = .ok out ∧
      valid kind contract out := by
  simp only [check, Bool.and_eq_true, List.all_eq_true, List.contains_iff_mem]
  constructor
  · rintro ⟨⟨f,g⟩, tags⟩
    have h : ∀ k, k ∈ child ↔ k ∈ parent := fun k => ⟨f k, g k⟩
    refine ⟨h, _, reorder child parent _ h, ?_⟩
    simpa [valid, packet] using tags
  · rintro ⟨same, out, bound, ok⟩
    rw [reorder child parent _ same] at bound
    cases bound
    refine ⟨⟨fun k => (same k).mp, fun k => (same k).mpr⟩, ?_⟩
    simpa [valid, packet] using ok

#print axioms reorder
#print axioms exact
end KeywordPacket
