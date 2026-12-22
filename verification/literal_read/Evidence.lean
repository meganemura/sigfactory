import Admission
namespace LiteralRead

-- Both lists are required for every source in the independent manifest.
-- Absence of a report represents incomplete extraction.
structure Report where
  writes : List Edit
  fallbacks : List String

def gather (read : Nat → Option Report) : List Nat → Option Report
  | [] => some ⟨[], []⟩
  | id :: ids => do
    let a ← read id
    let b ← gather read ids
    return ⟨a.writes ++ b.writes, a.fallbacks ++ b.fallbacks⟩

def check (tag : String) (owner : Nat) (read : Nat → Option Report) (ids : List Nat) : Bool :=
  match gather read ids with
  | none => false
  | some r => accept tag owner r.writes r.fallbacks

theorem complete_inputs (read : Nat → Option Report) (ids : List Nat)
    (r : Report) (h : gather read ids = some r) :
    ∀ id ∈ ids, ∃ a, read id = some a ∧
      a.writes ⊆ r.writes ∧ a.fallbacks ⊆ r.fallbacks := by
  induction ids generalizing r with
  | nil => simp
  | cons i ids ih =>
    cases ha : read i with
    | none => simp [gather,ha] at h
    | some a =>
      cases hb : gather read ids with
      | none => simp [gather,ha,hb] at h
      | some b =>
        simp [gather,ha,hb] at h
        subst r
        intro j hj
        rcases List.mem_cons.mp hj with eq | tail
        · subst j
          exact ⟨a,ha,List.subset_append_left ..,List.subset_append_left ..⟩
        · obtain ⟨c,hc,w,f⟩ := ih b hb j tail
          exact ⟨c,hc,List.Subset.trans w (List.subset_append_right ..),
            List.Subset.trans f (List.subset_append_right ..)⟩

theorem missing_denied (tag : String) (owner : Nat) (read : Nat → Option Report)
    (ids : List Nat) (id : Nat) (listed : id ∈ ids) (absent : read id = none) :
    check tag owner read ids = false := by
  unfold check
  cases h : gather read ids with
  | none => rfl
  | some r =>
    obtain ⟨a,ha,_⟩ := complete_inputs read ids r h id listed
    simp [absent] at ha

#print axioms missing_denied
end LiteralRead

namespace LiteralRead
def covered (read : Nat → Option Report) (ids : List Nat) (p : Report → Prop) :=
  ∃ i ∈ ids, ∃ a, read i = some a ∧ p a

theorem across_sources (tag : String) (owner : Nat) (read : Nat → Option Report)
    (ids : List Nat) (accepted : check tag owner read ids = true)
    (es : List Edit) (path : List Nat) (fb : Option String)
    (writes : ∀ e ∈ es, covered read ids (fun r => e ∈ r.writes))
    (missing : ∀ t, fb = some t → covered read ids (fun r => t ∈ r.fallbacks))
    (t : String) (returns : readOr (run empty es) path fb = some t) : t = tag := by
  unfold check at accepted
  cases h : gather read ids with
  | none => simp [h] at accepted
  | some r =>
    rw [h] at accepted
    have ok := ((accept_iff tag owner r.writes r.fallbacks).mp accepted).2
    apply ok es _ path fb _ t returns
    · intro e he
      obtain ⟨i,hi,a,ha,mem⟩ := writes e he
      obtain ⟨b,hb,w,_⟩ := complete_inputs read ids r h i hi
      rw [ha] at hb
      cases hb
      exact w mem
    · intro v hv
      obtain ⟨i,hi,a,ha,mem⟩ := missing v hv
      obtain ⟨b,hb,_,f⟩ := complete_inputs read ids r h i hi
      rw [ha] at hb
      cases hb
      exact f mem

def sample : Nat → Option Report
  | 0 => some ⟨[(0,some "Integer")],[]⟩
  | 1 => some ⟨[],[]⟩
  | 2 => some ⟨[],["Symbol"]⟩
  | _ => none
#guard check "Integer" 0 sample [0,1]
#guard !check "Integer" 0 sample [0,2]
#guard !check "Integer" 0 sample [0,3]
#guard !check "Integer" 0 sample [3,0]
#guard !check "Integer" 0 sample []
#print axioms across_sources
end LiteralRead
