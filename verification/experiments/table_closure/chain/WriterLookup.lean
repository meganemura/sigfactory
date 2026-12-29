namespace Chain.WriterLookup
variable {C N : Type}

theorem identify (ancestor : C → C → Prop) (defines : C → N → Prop)
    (seen : C → N → Prop) (required : List N) (actual chosen : C)
    (calls : ∀ n ∈ required, seen actual n)
    (coverage : ∀ c n, seen c n → ∃ a, ancestor c a ∧ defines a n)
    (unique : ∀ c, (∀ n ∈ required, ∃ a, ancestor c a ∧ defines a n) → c = chosen) :
    actual = chosen :=
  unique actual (fun n hn => coverage actual n (calls n hn))

#print axioms identify
end Chain.WriterLookup
