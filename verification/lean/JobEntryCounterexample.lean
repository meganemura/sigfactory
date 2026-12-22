import JobEntry

namespace Sigfactory.JobEntryCounterexample
open JobEntry RestReceiver

-- A classifier sees only source rows. A hidden entry may come from an old
-- payload or from direct invocation. The tags are the values at entry.
abbrev Classifier := List Route → Nat → Prop

def soundFor (accept : Classifier) (rows : List Route)
    (possible : List Nat → Prop) : Prop :=
  ∀ xs, possible xs → ∀ tag ∈ xs, accept rows tag

theorem hidden (accept : Classifier) (rows : List Route)
    (possible : List Nat → Prop)
    (ok : soundFor accept rows possible)
    (tag : Nat) (entry : possible [tag]) : accept rows tag :=
  ok [tag] entry tag (by simp)

-- The quantifier is conditional: not every runtime permits arbitrary tags.
theorem unrestricted (accept : Classifier) (rows : List Route)
    (possible : List Nat → Prop)
    (openEntry : ∀ t, possible [t]) (ok : soundFor accept rows possible) :
    ∀ t, accept rows t :=
  fun t => hidden accept rows possible ok t (openEntry t)

-- 0 represents String and 1 Integer. A syntactically complete list of
-- known source vectors can pass ready even when it omits a runtime route.
def rows : List Route := [⟨some 0, some [0]⟩]
def same (t : Nat) := [t]
def accepted : Classifier := fun rs t =>
  t ∈ candidates ⟨0,0,true,0⟩ same (calls 0 rs)

theorem omitted :
    ready 0 rows same = true ∧
    soundFor accepted rows (fun xs => xs = [0]) ∧
    ¬ soundFor accepted rows (fun xs => xs = [0] ∨ xs = [1]) := by
  refine ⟨by decide, ?_, ?_⟩
  · intro xs eq t mem
    subst xs
    simp at mem
    subst t
    exact (by decide : 0 ∈ candidates ⟨0,0,true,0⟩ same (calls 0 rows))
  · intro ok
    have h := hidden accepted rows _ ok 1 (.inr rfl)
    exact (by decide : 1 ∉ candidates ⟨0,0,true,0⟩ same (calls 0 rows)) h

#print axioms omitted
#print axioms unrestricted
end Sigfactory.JobEntryCounterexample
