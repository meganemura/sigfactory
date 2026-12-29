namespace Chain.Exits

variable {Value Error : Type}

inductive Outcome (V E : Type) where
  | normal (v : V)
  | early (v : V)
  | raised (e : E)

-- Results of the success continuation and handlers are final method
-- values. No ensure clause or retry is modeled.
inductive Finish (success : Value → Value → Prop) (handler : Error → Value → Prop) :
    Outcome Value Error → Value → Prop where
  | normal {x y} : success x y → Finish success handler (.normal x) y
  | early {v} : Finish success handler (.early v) v
  | rescued {e y} : handler e y → Finish success handler (.raised e) y

theorem covered (body : Outcome Value Error → Prop)
    (success : Value → Value → Prop) (handler : Error → Value → Prop)
    (ok : Value → Prop)
    (normal : ∀ x y, body (.normal x) → success x y → ok y)
    (early : ∀ v, body (.early v) → ok v)
    (rescued : ∀ e y, body (.raised e) → handler e y → ok y)
    {out v} (run : body out) (finish : Finish success handler out v) : ok v := by
  cases finish with
  | normal h => exact normal _ _ run h
  | early => exact early _ run
  | rescued h => exact rescued _ _ run h

-- A checked success continuation cannot cover a bypassing return.
theorem bypass :
    Finish (fun _ v : Bool => v = true) (fun _ : Unit => fun _ => False)
      (.early false) false ∧ false ≠ true := ⟨.early, by decide⟩

#print axioms covered
#print axioms bypass
end Chain.Exits
