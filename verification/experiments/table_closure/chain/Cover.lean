namespace Chain.Cover

variable {Call Body Value : Type}

-- A shared implementation obligation ranges over every associated call.
-- Results may vary by call. Unknown dispatch must be handled directly.
theorem sound (runs : Call → Value → Prop) (entry : Call → Body → Prop)
    (exec : Call → Body → Value → Prop) (ok : Call → Value → Prop)
    (direct : Call → Prop) (shared : Body → Prop)
    (coverage : ∀ c v, runs c v → direct c ∨ ∃ b, entry c b ∧ exec c b v)
    (cover : ∀ c b, entry c b → direct c ∨ shared b)
    (checkCall : ∀ c, direct c → ∀ v, runs c v → ok c v)
    (checkBody : ∀ b, shared b → ∀ c, entry c b → ∀ v, exec c b v → ok c v) :
    ∀ c v, runs c v → ok c v := by
  intro c v run
  rcases coverage c v run with h | ⟨b, edge, step⟩
  · exact checkCall c h v run
  rcases cover c b edge with h | h
  · exact checkCall c h v run
  · exact checkBody b h c edge v step

-- Each matched pair must consume a different selected endpoint.
theorem lower {Index : Type} (left : Index → Call) (right : Index → Body)
    (uniqueL : Function.Injective left) (uniqueR : Function.Injective right)
    (entry : Call → Body → Prop) (matched : ∀ i, entry (left i) (right i))
    (direct : Call → Prop) (shared : Body → Prop)
    (cover : ∀ c b, entry c b → direct c ∨ shared b) :
    ∃ charge : Index → Sum (Subtype direct) (Subtype shared), Function.Injective charge := by
  classical
  let charge : Index → Sum (Subtype direct) (Subtype shared) := fun i =>
    if h : direct (left i) then .inl ⟨left i, h⟩
    else .inr ⟨right i, (cover _ _ (matched i)).resolve_left h⟩
  refine ⟨charge, ?_⟩
  intro i j eq
  unfold charge at eq
  split at eq <;> split at eq <;> simp at eq
  · exact uniqueL eq
  · exact uniqueR eq

#print axioms sound
#print axioms lower
end Chain.Cover
