namespace Chain.ScopeComposition

variable {V : Type}

-- Predicates describe possible normal rows, not materialized query results.
inductive Query (V : Type) where
  | source : (V → Prop) → Query V
  | restrict : Query V → (V → Prop) → Query V
  | either : Query V → Query V → Query V
  | distinct : Query V → Query V

def Rows : Query V → V → Prop
  | .source p, x => p x
  | .restrict q p, x => Rows q x ∧ p x
  | .either a b, x => Rows a x ∨ Rows b x
  | .distinct q, x => Rows q x

def Valid (model : V → Prop) : Query V → Prop
  | .source p => ∀ x, p x → model x
  | .restrict q _ => Valid model q
  | .either a b => Valid model a ∧ Valid model b
  | .distinct q => Valid model q

theorem sound (model : V → Prop) (q : Query V) (h : Valid model q)
    (x : V) (row : Rows q x) : model x := by
  induction q with
  | source _ => exact h x row
  | restrict _ _ ih => exact ih h row.1
  | either _ _ left right => exact row.elim (left h.1) (right h.2)
  | distinct _ ih => exact ih h row

def branch (model related keep : V → Prop) (flag : Bool) : Query V :=
  let filtered := Query.restrict (.source model) keep
  if flag then .distinct (.either (.source related) filtered) else filtered

theorem selected (model related keep : V → Prop)
    (association : ∀ x, related x → model x) (flag : Bool) (x : V)
    (finder : Rows (branch model related keep flag) x) : model x := by
  apply sound model _ _ x finder
  cases flag
  · exact fun _ hx => hx
  · exact ⟨association, fun _ hx => hx⟩

#print axioms sound
#print axioms selected

theorem throughSelected {M : Type} (model keep : V → Prop)
    (via middle : M → Prop) (endpoint : M → V → Prop)
    (first : ∀ m, via m → middle m)
    (second : ∀ m, middle m → ∀ x, endpoint m x → model x)
    (flag : Bool) (x : V)
    (finder : Rows (branch model (fun y => ∃ m, via m ∧ endpoint m y) keep flag) x) :
    model x := by
  apply selected model _ keep _ flag x finder
  intro y related
  obtain ⟨m, hm, hy⟩ := related
  exact second m (first m hm) y hy

#print axioms throughSelected

inductive Reach : (V → Prop) → V → Prop where
  | start {p : V → Prop} {x} : p x → Reach p x
  | step {p q : V → Prop} {x y} (edge : V → V → Prop) :
      Reach p x → edge x y → (∀ a b, p a → edge a b → q b) → Reach q y

theorem chainBound {p : V → Prop} {x} (run : Reach p x) : p x := by
  induction run with
  | start h => exact h
  | step _ _ link contract ih => exact contract _ _ ih link

#print axioms chainBound

theorem mapBound {W : Type} (rows : List V) (model : V → Prop)
    (project : V → W) (bound : W → Prop)
    (source : ∀ x ∈ rows, model x) (reader : ∀ x, model x → bound (project x)) :
    ∀ y ∈ rows.map project, bound y := by
  intro y hy
  obtain ⟨x, hx, rfl⟩ := List.mem_map.mp hy
  exact reader x (source x hx)

theorem filterBound (rows : List V) (model : V → Prop) (keep : V → Bool)
    (source : ∀ x ∈ rows, model x) :
    ∀ x ∈ rows.filter keep, model x := by
  intro x hx
  exact source x (List.mem_filter.mp hx).1

#print axioms mapBound
#print axioms filterBound
end Chain.ScopeComposition
