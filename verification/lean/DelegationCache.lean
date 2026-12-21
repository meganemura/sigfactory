import DelegationTemplate

namespace Sigfactory.DelegationCache
open DelegationTemplate GeneratedDelegation

-- One canonical name per batch, no alias, serialized completed calls.
-- Only requests that passed the owner method_defined? guard reach here.
abbrev Key := Nat × String
abbrev Cache := Key → Option Nat
abbrev Request := Key × Nat

def install (c : Cache) (r : Request) : Cache :=
  fun k => if k = r.1 then some ((c k).getD r.2) else c k

def replay (c : Cache) : List Request → Cache
  | [] => c
  | r :: rs => replay (install c r) rs

def first (k : Key) : List Request → Option Nat
  | [] => none
  | (key,id) :: rs => if key = k then some id else first k rs

theorem history (c : Cache) (rs : List Request) (k : Key) :
    replay c rs k = (c k).or (first k rs) := by
  induction rs generalizing c with
  | nil => cases h : c k <;> simp [replay, first, h]
  | cons r rs ih =>
    rcases r with ⟨key,id⟩
    by_cases eq : key = k
    · subst key
      cases h : c k <;> simp [replay, ih, install, first, h]
    · simp [replay, ih, install, first, eq, Ne.symm eq]

-- An existing owner definition bypasses cache lookup altogether.
def selected (owner : Option Nat) (c : Cache) (rs : List Request) (r : Request) :=
  owner.getD ((replay c rs r.1).getD r.2)

theorem provenance (owner c rs r) :
    selected owner c rs r =
      owner.getD ((c r.1).getD ((first r.1 rs).getD r.2)) := by
  unfold selected
  rw [history]
  cases c r.1 <;> rfl

-- A body id is a trusted identity for the reviewed named template,
-- including canonical selector. Check the actual source of the body.
def reuse (owner c rs r) (p : Pins) (st : State) :=
  selected owner c rs r == p.named &&
    GeneratedDelegation.check p {st with phase := .named}

theorem sound (owner c rs r p st) (body : Nat → Body)
    (review : body p.named = .named .selector .selector)
    (ok : reuse owner c rs r p st = true) (f : Frame) :
    deliver f (body (selected owner c rs r)) = some f ∧
    valid p {st with phase := .named} := by
  obtain ⟨id, lookup⟩ := Bool.and_eq_true_iff.mp ok
  rw [beq_iff_eq.mp id, review]
  exact ⟨preserves _ rfl f, (GeneratedDelegation.exact _ _).mp lookup⟩

#print axioms provenance
#print axioms sound
end Sigfactory.DelegationCache
