-- Connect the withdrawal theorem to parsed method declarations.
-- Parsing, key encoding and the application's declarations are inputs.
import Withdrawal

namespace Withdrawal.Emission

abbrev Overloads := List String

structure Evidence where
  parse : String → Overloads
  declared : Keys
  written : String → List Overloads
  fallback : String → List Overloads

-- Exactly one definition for each owned survivor. Existing declarations
-- take precedence. A removed key must agree with the independent skeleton.
def expected (g : Graph) (e : Evidence) (out : Keys) (k : String) : List Overloads :=
  if k ∈ e.declared then []
  else if k ∈ out then [e.parse (g.signature k)]
  else e.fallback k

def checkOn (g : Graph) (e : Evidence) (initial out scope : Keys) : Bool :=
  accepts g initial out &&
  scope.all fun k => e.written k == expected g e out k

def checkIn (g : Graph) (e : Evidence) (initial out scope : Keys) : Bool :=
  let declared := within e.declared
  let kept := within out
  accepts g initial out &&
  scope.all fun k => e.written k ==
    if declared.contains k then [] else if kept.contains k then [e.parse (g.signature k)] else e.fallback k

@[csimp] theorem check_in : @checkOn = @checkIn := by
  funext g e initial out scope
  simp [checkOn, checkIn, expected]

def checks (g : Graph) (e : Evidence) (initial out : Keys) :=
  checkOn g e initial out initial

theorem verified (g : Graph) (e : Evidence) (initial out : Keys)
    (h : checks g e initial out = true) :
    Greatest g initial out ∧
    (∀ k ∈ out, k ∉ e.declared → e.written k = [e.parse (g.signature k)]) ∧
    (∀ k ∈ initial, k ∈ e.declared → e.written k = []) ∧
    (∀ k ∈ initial, k ∉ e.declared → k ∉ out → e.written k = e.fallback k) := by
  simp only [checks, checkOn, Bool.and_eq_true, List.all_eq_true, beq_iff_eq] at h
  have best := accepted g initial out h.1
  refine ⟨best, ?_, ?_, ?_⟩
  · intro k hk own
    simpa [expected, own, hk] using h.2 k (best.1 hk)
  · intro k hk declared
    simpa [expected, declared] using h.2 k hk
  · intro k hk own lost
    simpa [expected, own, lost] using h.2 k hk

end Withdrawal.Emission
