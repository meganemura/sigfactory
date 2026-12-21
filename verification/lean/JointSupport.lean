namespace Sigfactory.JointSupport

-- Every premise in a rule is required. Rules for one conclusion are
-- alternatives. A rule with no premises is an explicit trusted seed.
abbrev Rule := List Nat × Nat

inductive Derived (rules : List Rule) : Nat → Prop
  | fire (r : Rule) (mem : r ∈ rules)
      (inputs : ∀ x ∈ r.1, Derived rules x) : Derived rules r.2

def enabled (seen : List Nat) (r : Rule) := r.1.all (seen.contains ·)

def ordered (rules : List Rule) (seen : List Nat) : List Nat → Bool
  | [] => true
  | x :: xs =>
    rules.any (fun r => r.2 == x && enabled seen r) && ordered rules (x :: seen) xs

def check (rules : List Rule) (facts : List Nat) :=
  ordered rules [] facts && rules.all (fun r => !enabled facts r || facts.contains r.2)

theorem sound (rules seen facts) (base : ∀ x ∈ seen, Derived rules x)
    (ok : ordered rules seen facts = true) : ∀ x ∈ facts, Derived rules x := by
  induction facts generalizing seen with
  | nil => simp
  | cons x xs ih =>
    obtain ⟨head,tail⟩ := Bool.and_eq_true_iff.mp ok
    obtain ⟨r,m,h⟩ := List.any_eq_true.mp head
    simp [enabled] at h
    have now : Derived rules x := h.1 ▸ Derived.fire r m (fun y hy => base y (h.2 y hy))
    simp only [List.forall_mem_cons]
    exact ⟨now, ih _ (List.forall_mem_cons.mpr ⟨now,base⟩) tail⟩

theorem exactSet (rules facts) (ok : check rules facts = true) (x : Nat) :
    x ∈ facts ↔ Derived rules x := by
  obtain ⟨a,b⟩ := Bool.and_eq_true_iff.mp ok
  constructor
  · exact sound rules [] facts (by simp) a x
  · intro h
    induction h with
    | fire r m _ ih =>
      have hit := List.all_eq_true.mp b r m
      have ready : enabled facts r = true := by simpa [enabled] using ih
      simpa [ready] using hit

-- 0: selector proof, 1: hook proof, 2: independent alternative.
def rules : List Rule := [([0,1],3), ([2],3), ([3],1)]
example : check (([],0)::rules) [0] = true := by decide
example : check (([],0)::rules) [0,1,3] = false := by decide
example : check (([],0)::([],1)::rules) [0,1,3] = true := by decide
example : check (([],0)::([],2)::rules) [0,2,3,1] = true := by decide
#print axioms exactSet
end Sigfactory.JointSupport
