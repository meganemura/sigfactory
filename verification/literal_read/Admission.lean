import SingleTag
namespace LiteralRead
-- The input describes an envelope of possible events for one name.
-- Every finite sequence over writes, every path and every fallback is allowed.
def empty : Store := fun _ => none

def admits (tag : String) (writes : List Edit) (fallbacks : List String) : Bool :=
  writes.all (fun e => match e.2 with
    | none => true
    | some v => v == tag) && fallbacks.all (· == tag)

def valid (tag : String) (writes : List Edit) (fallbacks : List String) : Prop :=
  ∀ (es : List Edit), (∀ e ∈ es, e ∈ writes) →
    ∀ (path : List Nat) (fb : Option String), (∀ t, fb = some t → t ∈ fallbacks) →
      ∀ t, readOr (run empty es) path fb = some t → t = tag

theorem exact_envelope (tag : String) (writes : List Edit) (fallbacks : List String) :
    admits tag writes fallbacks = true ↔ valid tag writes fallbacks := by
  unfold admits
  rw [Bool.and_eq_true, List.all_eq_true, List.all_eq_true]
  constructor
  · rintro ⟨hw,hf⟩ es he path fb hfb t ht
    apply readOr_safe tag empty path es fb _ _ _ t ht
    · simp [Compatible,empty]
    · intro i v hv
      simpa using hw (i,some v) (he _ hv)
    · intro v hv
      simpa using hf v (hfb v hv)
  · intro h
    constructor
    · rintro ⟨i, _ | v⟩ hm
      · rfl
      · have w := h [(i,some v)] (by simpa) [i] none (by simp) v
        simpa using w (by simp [run,readOr,lookup])
    · intro v hv
      have w := h [] (by simp) [0] (some v) (by simpa) v
      simpa using w (by simp [run,readOr,lookup,empty])

#print axioms exact_envelope
#guard admits "Integer" [(0,some "Integer"),(1,none)] []
#guard !admits "Integer" [(0,some "Integer")] ["Symbol"]
#guard !admits "Integer" [(0,some "Integer"),(1,some "Symbol")] []
#guard admits "Integer" [(0,some "Integer"),(1,some "Integer")] ["Integer"]
end LiteralRead

namespace LiteralRead
-- Require a real binding candidate, so empty evidence alone cannot pass.
def accept (tag : String) (owner : Nat) (writes : List Edit) (fallbacks : List String) : Bool :=
  writes.contains (owner, some tag) && admits tag writes fallbacks

theorem accept_iff (tag : String) (owner : Nat) (writes : List Edit) (fb : List String) :
    accept tag owner writes fb = true ↔
    (owner,some tag) ∈ writes ∧ valid tag writes fb := by
  simp [accept,exact_envelope]

#guard !accept "Integer" 0 [] []
#guard !accept "Integer" 0 [(1,some "Integer")] []
#guard accept "Integer" 0 [(0,some "Integer"),(1,some "Integer")] []
#print axioms accept_iff
end LiteralRead
