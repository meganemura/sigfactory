namespace Sigfactory.CaseReturns

-- Model normal selection of a when arm. Guard outcomes are independent
-- overapproximations. An absent else falls through to Ruby nil.
inductive Value where
  | text (s : String)
  | nil
  deriving DecidableEq

def choose (fallback : Value) : List (Bool × Value) → Value
  | [] => fallback
  | (hit, v) :: rest => if hit then v else choose fallback rest

def IsText (v : Value) := ∃ s, v = Value.text s

def AllText (arms : List Value) (fallback : Value) :=
  ∀ v ∈ fallback :: arms, IsText v

-- Every abstract arm can be selected, including fallthrough.
theorem exact (arms : List Value) (fallback : Value) :
    AllText arms fallback ↔
    ∀ tests : List (Bool × Value), tests.map Prod.snd = arms → IsText (choose fallback tests) := by
  constructor
  · intro h tests eq
    subst arms
    induction tests with
    | nil => exact h _ (by simp [choose])
    | cons pair rest ih =>
      rcases pair with ⟨hit, v⟩
      cases hit
      · apply ih
        intro x hx
        apply h
        simp at hx ⊢
        exact hx.imp_right Or.inr
      · exact h v (by simp)
  · intro h
    induction arms with
    | nil =>
      intro v hv
      simp at hv
      subst v
      exact h [] rfl
    | cons a rest ih =>
      have tail := ih (by
        intro tests eq
        exact h ((false,a) :: tests) (by simp [eq]))
      have head : IsText a := by
        exact h ((true,a) :: rest.map (fun x => (false,x))) (by simp [Function.comp_def])
      intro x hx
      rcases List.mem_cons.mp hx with eq | hx
      · exact tail x (by simp [eq])
      rcases List.mem_cons.mp hx with eq | hx
      · exact eq.symm ▸ head
      · exact tail x (by simp [hx])

def stringArm : Value → Bool
  | .text _ => true
  | .nil => false

structure Evidence where
  key : String
  arms : List Value
  fallback : Value
  rounds : List (String × String)
  saved : String × String
  definitions : List (String × List String)

def output (k : String) := (k, ["() ?{ (?) -> untyped } -> ::String"])
def result (k : String) := (k, "::String")

def Verified (e : Evidence) : Prop :=
  e.rounds = [result e.key, result e.key] ∧ e.saved = result e.key ∧
  e.definitions = [output e.key] ∧
  ∀ tests : List (Bool × Value), tests.map Prod.snd = e.arms →
    IsText (choose e.fallback tests)

theorem verified (e : Evidence)
    (stable : e.rounds = [result e.key, result e.key])
    (saved : e.saved = result e.key)
    (emitted : e.definitions = [output e.key])
    (checked : (e.fallback :: e.arms).all stringArm = true) : Verified e := by
  refine ⟨stable, saved, emitted, (exact _ _).mp ?_⟩
  intro v hv
  have h := List.all_eq_true.mp checked v hv
  cases v with
  | nil => contradiction
  | text s => exact ⟨s, rfl⟩

-- Even with only string arms, missing else can produce nil.
#guard choose .nil [(false, .text "low")] == .nil
#guard choose (.text "") [(true, .text "low"), (true, .text "high")] == .text "low"

end Sigfactory.CaseReturns
