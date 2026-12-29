namespace Chain.Discovery

variable {V : Type}

inductive Mid (V : Type) where
  | batch : List V → Mid V
  | escape : V → Mid V

inductive MapRun : List V → Mid V → Prop where
  | empty : MapRun [] (.batch [])
  | step {x xs y ys} : MapRun xs (.batch ys) → MapRun (x :: xs) (.batch (y :: ys))
  | stop {x xs v} : MapRun (x :: xs) (.escape v)
  | propagate {x xs v} : MapRun xs (.escape v) → MapRun (x :: xs) (.escape v)

def Ordinary : Mid V → Prop
  | .batch _ => True
  | .escape _ => False

theorem mapJoin (join : Mid V → V → Prop) (string : V → Prop)
    (consumer : ∀ ys v, join (.batch ys) v → string v)
    {xs m v} (producer : MapRun xs m) (ordinary : Ordinary m)
    (run : join m v) : string v := by
  cases producer with
  | empty => exact consumer _ _ run
  | step _ => exact consumer _ _ run
  | stop => contradiction
  | propagate _ => contradiction

theorem whereFirst (model : V → Prop) (source : List V)
    (rows : ∀ v ∈ source, model v) {filtered : List V}
    (producer : ∀ v ∈ filtered, v ∈ source) {result : Option V}
    (consumer : result = filtered.head?) :
    result = none ∨ ∃ v, result = some v ∧ model v := by
  subst result
  cases filtered with
  | nil => exact .inl rfl
  | cons x xs => exact .inr ⟨x, rfl, rows x (producer x (by simp))⟩

#print axioms mapJoin
#print axioms whereFirst
end Chain.Discovery
