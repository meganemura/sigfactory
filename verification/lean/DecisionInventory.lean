import DecisionPaths

namespace Sigfactory.DecisionInventory
open DecisionPaths RecordClosure

-- Single file revision, positional slot zero. True denotes a nil outcome.
abbrev Site := Nat × Bool
def code (offset : Nat) (nilCase : Bool) := 2 * offset + nilCase.toNat

theorem unique (x y : Nat) (a b : Bool) :
    code x a = code y b ↔ x = y ∧ a = b := by
  cases a <;> cases b <;> simp [code] <;> omega

def paths (sites : List Site) :=
  sites.flatMap fun s => code s.1 false :: (if s.2 then [code s.1 true] else [])

def audit (sites : List Site) (rows : List Nat) (proofs : Nat → List Nat) (g : List Rule) :=
  (paths sites == rows) && check rows proofs (solve g)

theorem required (sites rows proofs g)
    (ok : audit sites rows proofs g = true)
    (x : Nat) (mayNil nilCase : Bool) (seen : (x,mayNil) ∈ sites)
    (possible : nilCase = true → mayNil = true) :
    code x nilCase ∈ rows ∧ ∃ n ∈ proofs (code x nilCase), Proven g n := by
  simp only [audit, Bool.and_eq_true, beq_iff_eq, DecisionPaths.exact] at ok
  have mem : code x nilCase ∈ rows := by
    rw [← ok.1]
    apply List.mem_flatMap.mpr
    refine ⟨(x,mayNil),seen,?_⟩
    cases nilCase <;> simp_all
  exact ⟨mem, ok.2.2 _ mem⟩

#print axioms required
end Sigfactory.DecisionInventory
