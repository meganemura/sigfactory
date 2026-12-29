namespace Chain.Params

-- At the outer cache boundary, nil and false both trigger a fresh
-- allocation. A dict passed to the writer is wrapped. Other truthy
-- values pass through unchanged.
inductive Kind where
  | nil | flagFalse | params | dict | array | scalar | foreign
  deriving DecidableEq
open Kind

def write : Kind → Kind
  | dict => params
  | k => k

def read : Kind → Kind
  | nil | flagFalse => params
  | k => k

def Good (k : Kind) := read k = params

theorem safeWrite (k : Kind) :
    Good (write k) ↔ k = dict ∨ k = params ∨ k = nil ∨ k = flagFalse := by
  cases k <;> simp [Good, read, write]

inductive Cached : Kind → Prop where
  | initial : Cached nil
  | memo {k} : Cached k → Cached (read k)
  | setter {k v} : Cached k → Good (write v) → Cached (write v)

theorem invariant {k} (h : Cached k) : Good k := by
  induction h with
  | initial => rfl
  | memo _ ih => unfold Good at *; rw [ih]; rfl
  | setter _ ok _ => exact ok

theorem bypass : read (write scalar) ≠ params := by decide

-- Only a normal single-key lookup is represented. Once hashes are
-- wrapped, all remaining non-parameter results need a no-send premise.
def convert : Kind → Kind
  | dict => params
  | k => k

theorem chain {Value : Type} (send : Kind → Value → Prop) (ok : Value → Prop)
    (lookup : Kind → Kind → Prop)
    (closed : ∀ k, lookup params k → k ≠ foreign)
    (normal : ∀ v, send params v → ok v)
    (absent : ∀ k v, k ≠ foreign → k ≠ params → ¬ send k v)
    {cache k v} (c : Cached cache) (step : lookup (read cache) k)
    (result : send (convert k) v) : ok v := by
  have eq : read cache = params := invariant c
  rw [eq] at step
  have h : convert k ≠ foreign := by
    have := closed k step
    cases k <;> simp_all [convert]
  by_cases isParam : convert k = params
  · rw [isParam] at result
    exact normal v result
  · exact False.elim (absent _ _ h isParam result)

#print axioms safeWrite
#print axioms invariant
#print axioms chain
end Chain.Params
