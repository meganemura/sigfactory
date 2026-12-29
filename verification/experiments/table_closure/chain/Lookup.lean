namespace Chain.Lookup

variable {Call Body : Type}

-- Unique compatible bodies determine dispatch only if every actual
-- destination is indexed and the shape filter keeps it.
theorem resolved (actual indexed fits : Call → Body → Prop)
    (chosen : Call → Body)
    (covers : ∀ c b, actual c b → indexed c b)
    (keeps : ∀ c b, actual c b → fits c b)
    (unique : ∀ c b, indexed c b → fits c b → b = chosen c) :
    ∀ c b, actual c b → b = chosen c :=
  fun c b h => unique c b (covers c b h) (keeps c b h)

-- The unindexed body can accept exactly the same arguments.
theorem missing :
    ∃ (actual indexed fits : Bool → Prop),
      (∃ b, indexed b ∧ fits b) ∧
      (∀ b, indexed b → fits b → b = true) ∧
      (∀ b, actual b → fits b) ∧ actual false := by
  refine ⟨(· = false), (· = true), fun _ => True, ⟨true, rfl, trivial⟩, ?_, ?_, rfl⟩
  · exact fun _ h _ => h
  · exact fun _ _ => trivial

#print axioms resolved
#print axioms missing
end Chain.Lookup
