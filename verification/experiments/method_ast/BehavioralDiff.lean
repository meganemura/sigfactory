namespace BehavioralDiff

abbrev Value := Option Bool

inductive Expr where
  | input
  | literal (x : Value)
  | negate (e : Expr)
  | isNil (e : Expr)
  | fallback (a b : Expr)
  | both (a b : Expr)
  | branch (guard yes no : Expr)
  | call (body arg : Expr)

def run : Expr → Value → Value
  | .input, x => x
  | .literal v, _ => v
  | .negate e, x => some (!(run e x).getD false)
  | .isNil e, x => some (run e x).isNone
  | .fallback a b, x => if (run a x).getD false then some true else run b x
  | .both a b, x => if (run a x).getD false then run b x else run a x
  | .branch g a b, x => if (run g x).getD false then run a x else run b x
  | .call body arg, x => run body (run arg x)

theorem unlessSwap (g a b : Expr) (x : Value) :
    run (.branch (.negate g) a b) x = run (.branch g b a) x := by
  simp only [run, Option.getD_some]
  by_cases h : (run g x).getD false = true <;> simp [h]

theorem omittedElse (g a : Expr) (x : Value) (h : run g x ≠ some true) :
    run (.branch g a (.literal none)) x = none := by
  simp only [run]
  cases e : run g x with
  | none => rfl
  | some v => cases v <;> simp_all

#print axioms unlessSwap
#print axioms omittedElse

inductive Query where
  | blank | present | presence

def contract (q : Query) (x : Value) : Value :=
  match q, x with
  | .blank, some true => some false
  | .blank, _ => some true
  | .present, some true => some true
  | .present, _ => some false
  | .presence, some true => some true
  | .presence, _ => none

def predicate (q : Query) (e : Expr) : Expr :=
  match q with
  | .blank => .negate e
  | .present => .negate (.negate e)
  | .presence => .branch e (.literal (some true)) (.literal none)

theorem predicateContract (q : Query) (e : Expr) (x : Value) :
    run (predicate q e) x = contract q (run e x) := by
  cases h : run e x with
  | none => cases q <;> simp [predicate, run, h, contract]
  | some b => cases b <;> cases q <;> simp [predicate, run, h, contract]

#print axioms predicateContract

structure Guard where
  predicate : Expr
  positive : Bool
  result : Expr

def firstReturn (x : Value) : List Guard → Option Value
  | [] => none
  | g :: gs => if (run g.predicate x).getD false = g.positive
      then some (run g.result x) else firstReturn x gs

def lower (tail : Expr) : List Guard → Expr
  | [] => tail
  | g :: gs => if g.positive then .branch g.predicate g.result (lower tail gs)
      else .branch g.predicate (lower tail gs) g.result

theorem guardOrder (tail : Expr) (guards : List Guard) (x : Value) :
    run (lower tail guards) x = (firstReturn x guards).getD (run tail x) := by
  induction guards with
  | nil => rfl
  | cons g gs ih =>
    cases hp : g.positive <;> by_cases h : (run g.predicate x).getD false = true <;>
      simp [lower, firstReturn, hp, run, h, ih]

#print axioms guardOrder

abbrev Witness := Value × Value × Value

def delta (a b : Expr) : List Witness :=
  [none, some false, some true].filterMap fun x =>
    if run a x = run b x then none else some (x, run a x, run b x)

theorem exactDelta (a b : Expr) (x old new : Value) :
    (x, old, new) ∈ delta a b ↔
      run a x = old ∧ run b x = new ∧ old ≠ new := by
  unfold delta
  rw [List.mem_filterMap]
  constructor
  · rintro ⟨y, _, h⟩
    split at h
    · contradiction
    · simp only [Option.some.injEq, Prod.mk.injEq] at h
      obtain ⟨rfl, rfl, rfl⟩ := h
      simp_all
  · rintro ⟨rfl, rfl, h⟩
    refine ⟨x, ?_, by simp [h]⟩
    cases x with
    | none => simp
    | some v => cases v <;> simp

theorem preserved (a b : Expr) (empty : delta a b = []) :
    ∀ x, run a x = run b x := by
  intro x
  apply Classical.byContradiction
  intro ne
  have hit := (exactDelta a b x _ _).mpr ⟨rfl, rfl, ne⟩
  simp [empty] at hit

#print axioms exactDelta
#print axioms preserved
inductive Scope where
  | zero
  | boolean
  | nullable

-- Zero uses none as a private placeholder for the sole empty argument list.
def allows : Scope → Value → Bool
  | .zero, x => x.isNone
  | .boolean, x => x.isSome
  | .nullable, _ => true

def restricted (s : Scope) (a b : Expr) :=
  (delta a b).filter fun w => allows s w.1

theorem exactRestricted (s : Scope) (a b : Expr) (x old new : Value) :
    (x, old, new) ∈ restricted s a b ↔
      (run a x = old ∧ run b x = new ∧ old ≠ new) ∧ allows s x = true := by
  simp only [restricted, List.mem_filter, exactDelta]

theorem preservedOn (s : Scope) (a b : Expr) (empty : restricted s a b = []) :
    ∀ x, allows s x = true → run a x = run b x := by
  intro x allowed
  apply Classical.byContradiction
  intro ne
  have hit := (exactRestricted s a b x _ _).mpr ⟨⟨rfl, rfl, ne⟩, allowed⟩
  simp [empty] at hit

#print axioms exactRestricted
#print axioms preservedOn
-- An opaque region has no certificate. Its index must stay in review.
abbrev Entry := Nat × Option (List Witness)

def review (entries : List Entry) : List Nat :=
  (entries.filter fun e => match e.2 with
    | some [] => false
    | _ => true).map Prod.fst

theorem hiddenChecked (entries : List Entry) (i : Nat) (result : Option (List Witness))
    (present : (i, result) ∈ entries) (hidden : i ∉ review entries) :
    result = some [] := by
  cases result with
  | none => exact False.elim (hidden (List.mem_map.mpr ⟨(i, none),
      List.mem_filter.mpr ⟨present, rfl⟩, rfl⟩))
  | some xs =>
    cases xs with
    | nil => rfl
    | cons x xs => exact False.elim (hidden (List.mem_map.mpr ⟨(i, some (x :: xs)),
        List.mem_filter.mpr ⟨present, rfl⟩, rfl⟩))

#print axioms hiddenChecked
end BehavioralDiff
