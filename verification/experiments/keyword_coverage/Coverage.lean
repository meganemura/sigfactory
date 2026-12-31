namespace KeywordCoverage

variable {Key Field : Type} {Tag : Sort _}

abbrev Mask (K : Type) := K → Bool

/-- A field may depend on the supplied bits in its own support. -/
def LocalOn (result : Mask Key → Field → Tag) (support : Field → Key → Prop) : Prop :=
  ∀ f a b, (∀ k, support f k → a k = b k) → result a f = result b f

def Covers (tests : Mask Key → Prop) (support : Field → Key → Prop) : Prop :=
  ∀ f (a : Mask Key), ∃ b, tests b ∧ ∀ k, support f k → a k = b k

theorem reduce (result : Mask Key → Field → Tag) (ok : Field → Tag → Prop)
    (support : Field → Key → Prop) (tests : Mask Key → Prop)
    (dep : LocalOn result support) (cover : Covers tests support) :
    (∀ a f, ok f (result a f)) ↔ (∀ b, tests b → ∀ f, ok f (result b f)) := by
  constructor
  · exact fun h b _ => h b
  · intro checked a f
    obtain ⟨b, use, same⟩ := cover f a
    rw [dep f a b same]
    exact checked b use f

/-- A required field may ignore its bit. Each optional field only needs
    to agree with the endpoint having the same presence at that key. -/
theorem endpoints (result : Mask Key → Key → Tag) (ok : Key → Tag → Prop)
    (dep : LocalOn result (fun f k => k = f)) :
    (∀ a f, ok f (result a f)) ↔
      (∀ f, ok f (result (fun _ => false) f)) ∧
      (∀ f, ok f (result (fun _ => true) f)) := by
  constructor
  · exact fun h => ⟨h _, h _⟩
  · intro checked a f
    have eq := dep f a (fun _ => a f) (by intro k hk; subst k; rfl)
    rw [eq]
    cases a f
    · exact checked.1 f
    · exact checked.2 f

theorem fixed_inputs (given fallback : Key → Tag) :
    LocalOn (fun a k => if a k then given k else fallback k) (fun f k => k = f) := by
  intro f a b h
  simp only [h f rfl]

/-- A second default reading the first input can fail only on a mixed call. -/
def mixed (a : Mask Bool) (_ : Unit) : Bool := a false && !a true

example : mixed (fun _ => false) () = false ∧ mixed (fun _ => true) () = false ∧
    mixed (fun k => !k) () = true := by decide

#print axioms reduce
#print axioms endpoints
#print axioms fixed_inputs
/-- If all local predicates transfer from a test suite, then the
    suite must cover every supported pattern. -/
theorem necessary (support : Field → Key → Prop) (tests : Mask Key → Prop)
    (complete : ∀ result : Mask Key → Field → Prop, LocalOn result support →
      (∀ b, tests b → ∀ f, result b f) → ∀ a f, result a f) :
    Covers tests support := by
  let seen : Mask Key → Field → Prop :=
    fun a f => ∃ b, tests b ∧ ∀ k, support f k → a k = b k
  have dep : LocalOn seen support := by
    intro f a b eq
    apply propext
    constructor
    · rintro ⟨w, hw, same⟩
      exact ⟨w, hw, fun k hk => (eq k hk).symm.trans (same k hk)⟩
    · rintro ⟨w, hw, same⟩
      exact ⟨w, hw, fun k hk => (eq k hk).trans (same k hk)⟩
  intro f a
  exact complete seen dep (fun b hb _ => ⟨b, hb, fun _ _ => rfl⟩) a f

#print axioms necessary
end KeywordCoverage
