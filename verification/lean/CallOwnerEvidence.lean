import CallAnchor

/- Owner lists before pooling. The caller supplies a common key space for
   one source version and emits one report per observation, even for a
   missing method. A report must describe the syntax site at its key.
   This model cannot detect a dropped report, a bad source map, or an
   owner incorrectly reported for a singleton override. -/
namespace Sigfactory.CallOwnerEvidence
open EvidenceBinding

abbrev Reports := List (Nat × List Nat)

-- Reserve zero for an unresolved observation. Owner zero remains usable.
def encode (k : Nat) (owners : List Nat) : Rows :=
  match owners with
  | [] => [(k, 0)]
  | x :: xs => (x :: xs).map fun owner => (k, owner + 1)

def rows (reports : Reports) : Rows :=
  reports.flatMap fun r => encode r.1 r.2

def accepts (sites : Rows) (reports : Reports) (k expected : Nat) : Bool :=
  CallAnchor.accepts sites (rows reports) k (expected + 1)

theorem exact_condition (sites : Rows) (reports : Reports) (k expected : Nat) :
    accepts sites reports k expected = true ↔
    (∃ site, bucket sites k = [site]) ∧
    (∃ owners, (k, owners) ∈ reports) ∧
    ∀ owners, (k, owners) ∈ reports →
      owners ≠ [] ∧ ∀ owner ∈ owners, owner = expected := by
  constructor
  · intro ok
    obtain ⟨one, witness, agree⟩ := CallAnchor.consensus sites (rows reports) k (expected + 1) ok
    refine ⟨one, ?_, ?_⟩
    · obtain ⟨⟨j, os⟩, mem, h⟩ := List.mem_flatMap.mp witness
      cases os with
      | nil => simp [encode] at h
      | cons a as =>
        obtain ⟨_, _, eq⟩ := List.mem_map.mp h
        have : j = k := congrArg Prod.fst eq
        exact ⟨_, this ▸ mem⟩
    · intro os mem
      cases os with
      | nil =>
        have h := agree 0 (List.mem_flatMap.mpr ⟨(k, []), mem, by simp [encode]⟩)
        simp at h
      | cons a as =>
        refine ⟨by simp, ?_⟩
        intro owner ho
        exact Nat.succ.inj (agree (owner + 1) (List.mem_flatMap.mpr
          ⟨(k, a :: as), mem, List.mem_map.mpr ⟨owner, ho, rfl⟩⟩))
  · rintro ⟨⟨site, one⟩, ⟨os, mem⟩, valid⟩
    have nonempty : (bucket (rows reports) k).isEmpty = false := by
      obtain ⟨a, as, rfl⟩ := List.exists_cons_of_ne_nil (valid os mem).1
      have m : (k, a + 1) ∈ rows reports :=
        List.mem_flatMap.mpr ⟨(k, a :: as), mem, List.mem_map.mpr ⟨a, by simp, rfl⟩⟩
      have b : a + 1 ∈ bucket (rows reports) k :=
        List.mem_map.mpr ⟨(k, a + 1), List.mem_filter.mpr ⟨m, by simp⟩, rfl⟩
      cases h : bucket (rows reports) k <;> simp_all
    simp only [accepts, CallAnchor.accepts, one, nonempty, Bool.and_eq_true,
      List.all_eq_true, beq_iff_eq]
    refine ⟨by simp, ?_⟩
    intro v hv
    obtain ⟨⟨j,t⟩, m, rfl⟩ := List.mem_map.mp hv
    obtain ⟨row, e⟩ := List.mem_filter.mp m
    simp at e
    subst j
    obtain ⟨⟨i, l⟩, seen, emitted⟩ := List.mem_flatMap.mp row
    cases l with
    | nil =>
      simp [encode] at emitted
      exact ((valid [] (emitted.1 ▸ seen)).1 rfl).elim
    | cons a as =>
      obtain ⟨o, ho, eq⟩ := List.mem_map.mp emitted
      change (i, o + 1) = (k, t) at eq
      cases eq
      exact congrArg Nat.succ ((valid _ seen).2 o ho)

-- Flattening [7] and [] drops the failed observation.
example : CallAnchor.accepts [(1,0)] [(1,7)] 1 7 = true := by decide
example : accepts [(1,0)] [(1,[7]), (1,[])] 1 7 = false := by decide
example : accepts [(1,0), (1,1)] [(1,[7])] 1 7 = false := by decide
example : accepts [(1,0)] [(1,[0]), (1,[0,0])] 1 0 = true := by decide

#print axioms exact_condition
end Sigfactory.CallOwnerEvidence
