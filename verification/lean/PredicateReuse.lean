import PredicateTree
namespace Sigfactory.PredicateTree

theorem reuse (old new : Nat → Option Bool) (e : Expr) (b : Bool) (xs : List Nat)
    (run : decideTree old e = some (b, xs))
    (same : ∀ i ∈ xs, new i = old i) :
    decideTree new e = some (b, xs) := by
  induction e generalizing b xs with
  | leaf i =>
    cases h : old i <;> simp [decideTree, h] at run
    obtain ⟨rfl, rfl⟩ := run
    simp [decideTree, same i (by simp), h]
  | gate k x y ihx ihy =>
    cases left : decideTree old x with
    | none => simp [decideTree, left] at run
    | some p =>
      obtain ⟨v, trace⟩ := p
      by_cases test : v = k
      · cases right : decideTree old y with
        | none => simp [decideTree, left, test, right] at run
        | some q =>
          obtain ⟨w, rest⟩ := q
          simp [decideTree, left, test, right] at run
          obtain ⟨rfl, rfl⟩ := run
          have a := ihx _ _ left (fun i hi => same i (by simp [hi]))
          have c := ihy _ _ right (fun i hi => same i (by simp [hi]))
          simp [decideTree, a, test, c]
      · simp [decideTree, left, test] at run
        obtain ⟨rfl, rfl⟩ := run
        simp [decideTree, ihx _ _ left same, test]

open ControllerRenders

theorem reuseValues (old new : Nat → Option Value) (e : Expr) (v : Value) (xs : List Nat)
    (run : eval old e = some (v, xs))
    (same : ∀ i ∈ xs, (new i).map truthy = (old i).map truthy) :
    ∃ w, eval new e = some (w, xs) ∧ truthy w = truthy v := by
  have result := reuse (fun i => (old i).map truthy) (fun i => (new i).map truthy)
    e (truthy v) xs (by rw [correct, run]; rfl) same
  rw [correct] at result
  cases h : eval new e with
  | none => simp [h] at result
  | some p =>
    obtain ⟨w, ys⟩ := p
    simp [h, project] at result
    exact ⟨w, by simp [result.2], result.1⟩

theorem visited (env : Nat → Option Bool) (e : Expr) (b : Bool) (xs : List Nat)
    (run : decideTree env e = some (b, xs)) :
    ∀ i ∈ xs, env i ≠ none := by
  induction e generalizing b xs with
  | leaf i =>
    cases h : env i <;> simp [decideTree, h] at run
    obtain ⟨rfl, rfl⟩ := run
    simp [h]
  | gate k x y ihx ihy =>
    cases left : decideTree env x with
    | none => simp [decideTree, left] at run
    | some p =>
      obtain ⟨v, trace⟩ := p
      by_cases test : v = k
      · cases right : decideTree env y with
        | none => simp [decideTree, left, test, right] at run
        | some q =>
          obtain ⟨w, rest⟩ := q
          simp [decideTree, left, test, right] at run
          obtain ⟨rfl, rfl⟩ := run
          intro i hi
          exact (List.mem_append.mp hi).elim (ihx _ _ left i) (ihy _ _ right i)
      · simp [decideTree, left, test] at run
        obtain ⟨rfl, rfl⟩ := run
        exact ihx _ _ left

theorem eraseExact (env : Nat → Option Bool) (e : Expr) (b : Bool) (xs : List Nat)
    (run : decideTree env e = some (b, xs)) (drop : Nat → Bool) :
    (decideTree (fun i => if drop i then none else env i) e).isSome = true ↔
      ∀ i ∈ xs, drop i = false := by
  let reduced := fun i => if drop i then none else env i
  change (decideTree reduced e).isSome = true ↔ _
  constructor
  · intro ok
    obtain ⟨⟨c,ys⟩, rr⟩ := Option.isSome_iff_exists.mp ok
    have keep : ∀ i ∈ ys, drop i = false := by
      intro i hi
      have present := visited _ _ _ _ rr i hi
      cases h : drop i with
      | false => rfl
      | true => simp [reduced, h] at present
    have full := reuse reduced env e c ys rr (by intro i hi; simp [reduced, keep i hi])
    rw [run] at full
    cases full
    exact keep
  · intro keep
    rw [reuse env reduced e b xs run (by intro i hi; simp [reduced, keep i hi])]
    rfl

#print axioms reuseValues
#print axioms eraseExact
end Sigfactory.PredicateTree
