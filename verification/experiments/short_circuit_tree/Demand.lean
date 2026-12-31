namespace Demand
inductive V where
  | nilV | falseV | trueV | other
  deriving DecidableEq

def truth : V → Bool
  | .nilV | .falseV => false
  | _ => true

structure Need where
  noNil : Bool
  noOther : Bool

def accepts (need : Need) : V → Bool
  | .nilV => !need.noNil
  | .other => !need.noOther
  | _ => true

def left (need : Need) (isAnd : Bool) : Need :=
  if isAnd then ⟨need.noNil, false⟩ else ⟨false, need.noOther⟩

-- A left value only has to satisfy the demand if it can escape.
theorem exact_left (need : Need) (isAnd : Bool) (v : V) :
    accepts (left need isAnd) v = true ↔
    (truth v ≠ isAnd → accepts need v = true) := by
  cases isAnd <;> cases v <;> simp [accepts, left, truth]

-- Only evaluated occurrences are recorded.
inductive Trace where
  | result (v : V)
  | stop (isAnd : Bool) (lhs : Trace)
  | next (isAnd : Bool) (lhs rhs : Trace)

def value : Trace → V
  | .result v => v
  | .stop _ l => value l
  | .next _ _ r => value r

def valid : Trace → Prop
  | .result _ => True
  | .stop op l => valid l ∧ truth (value l) ≠ op
  | .next op l r => valid l ∧ truth (value l) = op ∧ valid r

def check (need : Need) : Trace → Prop
  | .result v => accepts need v = true
  | .stop op l => check (left need op) l
  | .next op l r => check (left need op) l ∧ check need r

theorem exact_trace (t : Trace) (h : valid t) (n : Need) :
    check n t ↔ accepts n (value t) = true := by
  induction t generalizing n with
  | result v => rfl
  | stop op l ih =>
    obtain ⟨hl, hs⟩ := h
    rw [check, value, ih hl, exact_left]
    simp [hs]
  | next op l r il ir =>
    obtain ⟨hl, hs, hr⟩ := h
    rw [check, value, il hl, ir hr, exact_left]
    simp [hs]

theorem boolean_result (t : Trace) (h : valid t) :
    check ⟨true, true⟩ t ↔ value t = .falseV ∨ value t = .trueV := by
  rw [exact_trace t h]
  cases value t <;> simp [accepts]

-- Each occurrence has its own upper bound on normal results.
inductive Plan where
  | leaf (allowed : List V)
  | branch (isAnd : Bool) (lhs rhs : Plan)

inductive Fits : Plan → Trace → Prop where
  | leaf {vs v} : v ∈ vs → Fits (.leaf vs) (.result v)
  | stop {op l r a} : Fits l a → truth (value a) ≠ op →
      Fits (.branch op l r) (.stop op a)
  | next {op l r a b} : Fits l a → truth (value a) = op → Fits r b →
      Fits (.branch op l r) (.next op a b)

def possible : Plan → List V
  | .leaf vs => vs
  | .branch op l r =>
    let xs := possible l
    xs.filter (fun v => truth v != op) ++
      (if xs.any (fun v => truth v == op) then possible r else [])

theorem possible_iff (p : Plan) (v : V) :
    v ∈ possible p ↔ ∃ t, Fits p t ∧ value t = v := by
  induction p generalizing v with
  | leaf vs =>
    constructor
    · exact fun h => ⟨.result v, .leaf h, rfl⟩
    · rintro ⟨t, h, rfl⟩
      cases h with
      | leaf hv => exact hv
  | branch op l r il ir =>
    simp only [possible, List.mem_append, List.mem_filter, bne_iff_ne]
    constructor
    · rintro (⟨hv, hs⟩ | hr)
      · obtain ⟨a, ha, rfl⟩ := (il v).mp hv
        exact ⟨.stop op a, .stop ha hs, rfl⟩
      · split at hr
        · rename_i h
          obtain ⟨w, hw, he⟩ := List.any_eq_true.mp h
          obtain ⟨a, ha, rfl⟩ := (il w).mp hw
          obtain ⟨b, hb, rfl⟩ := (ir v).mp hr
          exact ⟨.next op a b, .next ha (eq_of_beq he) hb, rfl⟩
        · simp at hr
    · rintro ⟨t, h, rfl⟩
      cases h with
      | stop ha hs => exact .inl ⟨(il _).mpr ⟨_, ha, rfl⟩, hs⟩
      | next ha he hb =>
        right
        have go : (possible l).any (fun w => truth w == op) = true :=
          List.any_eq_true.mpr ⟨_, (il _).mpr ⟨_, ha, rfl⟩, beq_iff_eq.mpr he⟩
        simp only [go, ↓reduceIte]
        exact (ir _).mpr ⟨_, hb, rfl⟩

theorem all_boolean (p : Plan) :
    (possible p).all (accepts ⟨true, true⟩) = true ↔
      ∀ t, Fits p t → value t = .falseV ∨ value t = .trueV := by
  rw [List.all_eq_true]
  constructor
  · intro h t ht
    have ok := h (value t) ((possible_iff p _).mpr ⟨t, ht, rfl⟩)
    cases eq : value t <;> simp [eq, accepts] at ok ⊢
  · intro all v hv
    obtain ⟨t, ht, rfl⟩ := (possible_iff p v).mp hv
    rcases all t ht with h | h <;> simp [h, accepts]

end Demand
