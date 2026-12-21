import RecordSyntax

namespace Sigfactory.ParametersMerge
open RecordMerge RecordRead RecordSyntax

inductive Key where
  | text (name : Nat)
  | symbol (name : Nat)

def canonical : Key → Nat
  | .text k | .symbol k => k

structure Params where
  fields : Nat → Cell
  permitted : Bool

def read (p : Params) (k : Key) := p.fields (canonical k)

-- Single symbol-valued keyword, no conflict block.
def merge (p : Params) (key id : Nat) : Params :=
  { p with fields := fun k =>
      choose (p.fields k) (if k = key then patch p.fields (lower (.symbol id)) else none) }

theorem observation (p key id k) :
    read (merge p key id) k =
      (if canonical k = key then some (id + 1) else read p k) ∧
    (merge p key id).permitted = p.permitted := by
  simp only [read, merge, preserves, eval]
  split <;> simp [choose]

theorem aliases (p key id) :
    read (merge p key id) (.text key) = some (id + 1) ∧
    read (merge p key id) (.symbol key) = some (id + 1) := by
  simp [fun k => (observation p key id k).1, canonical]

#print axioms observation
#print axioms aliases
end Sigfactory.ParametersMerge
