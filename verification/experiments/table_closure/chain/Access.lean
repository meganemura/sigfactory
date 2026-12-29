namespace Chain.Access
variable {V : Type}

inductive History (ok : V → Prop) : Option V → Prop where
  | fresh : History ok none
  | store {s v} : History ok s → ok v → History ok (some v)
  | preserve {s} : History ok s → History ok s

theorem read {ok : V → Prop} {s : Option V} (h : History ok s)
    {v : V} (reader : s = some v) : ok v := by
  induction h with
  | fresh => contradiction
  | store _ value _ => cases reader; exact value
  | preserve _ ih => exact ih reader

theorem transfer {ok : V → Prop} {s : Option V} {v out : V}
    (prior : History ok s) (argument : ok v)
    (readBack : some v = some out) : ok out :=
  read (.store prior argument) readBack

#print axioms read
#print axioms transfer
end Chain.Access
