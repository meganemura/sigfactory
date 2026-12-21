-- Effects before entry to a block with one optional parameter.
import YieldNilDiff
namespace Sigfactory.YieldDefaultEffects
open YieldNilDiff

inductive Expr where
  | value (tag : Nat)
  | fail
  | assign (n : Nat) (rest : Expr)
  | log (n : Nat) (rest : Expr)
  | ifZero (yes no : Expr)

inductive Entry where
  | enter (binding : Observation)
  | raised
  deriving DecidableEq, Repr

structure Outcome where
  entry : Entry
  state : Nat
  events : List Nat
  deriving DecidableEq, Repr

def run : Expr → Nat → Outcome
  | .value tag, s => ⟨.enter (bind (.optional tag) none), s, []⟩
  | .fail, s => ⟨.raised, s, []⟩
  | .assign n k, _ => run k n
  | .log n k, s =>
    let r := run k s
    {r with events := n :: r.events}
  | .ifZero yes no, s => if s = 0 then run yes s else run no s

def explicitNil (s : Nat) : Outcome :=
  ⟨.enter (bind (.optional 0) (some 0)), s, []⟩

-- Compare the final store to the original, allowing a restored write.
def unchanged (initial : Nat) : Expr → Nat → Bool
  | .value tag, s => tag == 0 && s == initial
  | .fail, _ | .log .., _ => false
  | .assign n k, _ => unchanged initial k n
  | .ifZero yes no, s => if s = 0 then unchanged initial yes s else unchanged initial no s

theorem exact (initial : Nat) (e : Expr) (s : Nat) :
    unchanged initial e s = true ↔ run e s = explicitNil initial := by
  induction e generalizing s with
  | value tag => simp [unchanged, run, explicitNil, YieldNilDiff.bind]
  | fail => simp [unchanged, run, explicitNil]
  | assign n k ih => exact ih n
  | log n k ih => simp [unchanged, run, explicitNil]
  | ifZero yes no iy ino =>
    by_cases h : s = 0 <;> simp [unchanged, run, h, iy, ino]

theorem continuation {α : Type} (observe : Outcome → α) (e : Expr) (s : Nat)
    (ok : unchanged s e s = true) :
    observe (run e s) = observe (explicitNil s) :=
  congrArg observe ((exact s e s).mp ok)

-- A single default can preserve behavior for only part of the input space.
theorem boundary (s : Nat) :
    run (.ifZero (.value 0) (.log 1 .fail)) s = explicitNil s ↔ s = 0 := by
  rw [← exact]
  by_cases h : s = 0 <;> simp [unchanged, h]

#print axioms exact
#print axioms continuation
#print axioms boundary
-- After an assignment, the remaining computation no longer reads the
-- initial store. It cannot restore both 1 and 2 from the same state.
theorem positive (e : Expr) (one : unchanged 1 e 1 = true)
    (two : unchanged 2 e 2 = true) (s : Nat) (nz : s ≠ 0) :
    unchanged s e s = true := by
  induction e with
  | value tag => simpa [unchanged] using one
  | fail | log => simp [unchanged] at one
  | assign n rest =>
    have a := (exact 1 rest n).mp one
    have b := (exact 2 rest n).mp two
    have eq := a.symm.trans b
    simp [explicitNil] at eq
  | ifZero yes no _ ih =>
    simp [unchanged, nz] at one two ⊢
    exact ih one two

theorem basis (e : Expr) :
    (∀ s, run e s = explicitNil s) ↔
      [0,1,2].all (fun s => unchanged s e s) = true := by
  simp only [List.all_cons, Bool.and_eq_true, List.all_nil, and_true]
  constructor
  · intro h
    exact ⟨(exact _ _ _).mpr (h 0), (exact _ _ _).mpr (h 1), (exact _ _ _).mpr (h 2)⟩
  · rintro ⟨zero, one, two⟩ s
    apply (exact _ _ _).mp
    by_cases h : s = 0
    · subst s; exact zero
    · exact positive e one two s h

-- Testing zero and a single positive store misses this reset.
example : let reset := Expr.ifZero (.value 0) (.assign 1 (.value 0))
          unchanged 0 reset 0 = true ∧ unchanged 1 reset 1 = true ∧
          unchanged 2 reset 2 = false := by decide
#print axioms basis
end Sigfactory.YieldDefaultEffects
