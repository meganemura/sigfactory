namespace OperatorResults

variable {S V E : Type}

abbrev Action (S V E : Type) := S → Except E V × S

def bind (a : Action S V E) (k : V → Action S V E) : Action S V E :=
  fun s => match a s with
    | (.ok v, t) => k v t
    | (.error e, t) => (.error e, t)

def update (read : S → V) (rhs : Action S V E)
    (op : V → V → Action S V E) (store : V → Action S V E) : Action S V E :=
  fun s => bind rhs (fun r => bind (op (read s) r) store) s

-- Preserve a state invariant on every exit. On success also require
-- a predicate relating the result to the final state.
def spec (I : S → Prop) (P : V → S → Prop) (a : Action S V E) :=
  ∀ s, I s → I (a s).2 ∧ ∀ v, (a s).1 = .ok v → P v (a s).2

theorem chain {I : S → Prop} {P Q : V → S → Prop}
    {a : Action S V E} {k : V → Action S V E}
    (ha : spec I P a)
    (hk : ∀ v t, I t → P v t →
      I (k v t).2 ∧ ∀ w, (k v t).1 = .ok w → Q w (k v t).2) :
    spec I Q (bind a k) := by
  intro s hs
  obtain ⟨ht, hp⟩ := ha s hs
  cases h : a s with
  | mk out t =>
    rw [h] at ht hp
    cases out with
    | error e => simp [bind, h, show I t from ht]
    | ok v => simpa [bind, h] using hk v t ht (hp v rfl)

theorem safe {I : S → Prop} {L R W : V → Prop}
    {read : S → V} {rhs : Action S V E}
    {op : V → V → Action S V E} {store : V → Action S V E}
    (left : ∀ s, I s → L (read s))
    (right : spec I (fun r _ => R r) rhs)
    (dispatch : ∀ l r, L l → R r → spec I (fun w _ => W w) (op l r))
    (write : ∀ w, W w → spec I (fun v t => v = w ∧ read t = v) (store w)) :
    spec I (fun v t => W v ∧ read t = v) (update read rhs op store) := by
  intro s hs
  have result : spec I (fun w _ => W w) (bind rhs (op (read s))) :=
    chain right (fun r t ht hr => dispatch _ r (left s hs) hr t ht)
  have both := chain result (k := store) (Q := fun v t => W v ∧ read t = v)
    (by
      intro w t ht hw
      obtain ⟨hi, post⟩ := write w hw t ht
      refine ⟨hi, ?_⟩
      intro v hv
      obtain ⟨eq, stored⟩ := post v hv
      exact ⟨eq.symm ▸ hw, stored⟩)
  have assoc : update read rhs op store s = bind (bind rhs (op (read s))) store s := by
    unfold update bind
    cases h : rhs s with
    | mk out t => cases out <;> rfl
  simp only [assoc]
  exact both s hs

-- Stop at the first error. Successful operations may be interleaved
-- arbitrarily provided each satisfies the same invariant.
def sequence (read : S → V) : List (Action S V E) → Action S V E
  | [] => fun s => (.ok (read s), s)
  | a :: rest => bind a (fun _ => sequence read rest)

theorem repeated {I : S → Prop} {W : V → Prop} {read : S → V}
    (actions : List (Action S V E))
    (initial : ∀ s, I s → W (read s))
    (each : ∀ a ∈ actions, spec I (fun _ _ => True) a) :
    spec I (fun v t => W v ∧ read t = v) (sequence read actions) := by
  induction actions with
  | nil =>
    intro s hs
    simp [sequence, hs, initial s hs]
  | cons a rest ih =>
    apply chain (each a (by simp))
    intro _ t ht _
    exact ih (fun b hb => each b (by simp [hb])) t ht

end OperatorResults
