namespace CallbackRoot

-- True means the slot holds the expected model. False includes nil.
-- A callback that halts does not enter the action at all.
inductive Step where
  | keep | set | clear | halt | either (a b : Step)

def outcomes : Step → Bool → List Bool
  | .keep, x => [x]
  | .set, _ => [true]
  | .clear, _ => [false]
  | .halt, _ => []
  | .either a b, x => outcomes a x ++ outcomes b x

def run : List Step → Bool → List Bool
  | [], x => [x]
  | s :: ss, x => (outcomes s x).flatMap (run ss)

inductive Reaches : List Step → Bool → Bool → Prop where
  | done (x) : Reaches [] x x
  | next {s ss x y z} : y ∈ outcomes s x → Reaches ss y z → Reaches (s :: ss) x z

theorem exactRun (steps : List Step) (x z : Bool) :
    z ∈ run steps x ↔ Reaches steps x z := by
  induction steps generalizing x with
  | nil =>
    constructor
    · intro h
      simp [run] at h
      subst z
      exact .done x
    · intro h
      cases h
      simp [run]
  | cons s ss ih =>
    rw [run, List.mem_flatMap]
    constructor
    · rintro ⟨y, hy, hz⟩
      exact .next hy ((ih y).mp hz)
    · intro h
      cases h with
      | next hy hz => exact ⟨_, hy, (ih _).mpr hz⟩

def initialized (steps : List Step) : Bool :=
  let states := run steps false
  states.contains true && !(states.contains false)

theorem criterion (steps : List Step) :
    initialized steps = true ↔ Reaches steps false true ∧ ¬ Reaches steps false false := by
  simp [initialized, ← exactRun]

example : initialized [.either .set .halt] = true := by decide
example : initialized [.either .set .keep] = false := by decide
example : initialized [.halt] = false := by decide
example : initialized [] = false := by decide
#print axioms criterion
end CallbackRoot
