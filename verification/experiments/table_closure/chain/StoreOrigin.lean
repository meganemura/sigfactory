namespace Chain.StoreOrigin
variable {V : Type}

def Bound (model : V → Prop) (value : Option V) :=
  ∀ v, value = some v → model v

inductive Local (query : Option V → Prop) : Option V → Prop where
  | initial : Local query none
  | assign {x} : query x → Local query x
  | preserve {x} : Local query x → Local query x

theorem localBound (model : V → Prop) (query : Option V → Prop)
    (contract : ∀ x, query x → Bound model x) {x} (run : Local query x) :
    Bound model x := by
  induction run with
  | initial => intro v h; contradiction
  | assign h => exact contract _ h
  | preserve _ ih => exact ih

theorem combined (model : V → Prop) (cache fallback first : Option V → Prop)
    (a : ∀ x, cache x → Bound model x) (b : ∀ x, fallback x → Bound model x)
    (c : ∀ x, first x → Bound model x) {v}
    (write : first v ∨ Local (fun x => cache x ∨ fallback x) v) :
    Bound model v := by
  cases write with
  | inl h => exact c _ h
  | inr h => exact localBound model _ (fun x hx => hx.elim (a x) (b x)) h

#print axioms localBound
#print axioms combined
end Chain.StoreOrigin
