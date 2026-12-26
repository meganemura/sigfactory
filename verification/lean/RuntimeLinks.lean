import Promises

/- Flow.complete is about the translated program. To use it for Ruby,
cover every actual arrival, preserving its site, slot and runtime class.
Extra model events need not occur in Ruby. For a handwritten result the
slot must have a line, too. A reader that silently omits it cannot use
the absence of leaks as evidence for that result. -/
namespace Sigfactory.RuntimeLinks
open Promises Promises.Flow

theorem classified {input : Inputs} {names : Names} {code : List Op}
    {actual : List Arrival} {lines : Lines}
    (covered : actual ⊆ run input names code)
    (clean : Flow.leaks lines names code = [])
    (e : Arrival) (arrived : e ∈ actual) (t : Ty) (declared : lines e.place.slot = some t) :
    e.cls ∈ t := by
  apply Classical.byContradiction
  intro bad
  have mem := complete (covered arrived) (lines := lines) (fun h => bad (h t declared))
  simp [clean] at mem

-- A yield of a String (2) followed by block.call(43) or each(&block)
-- with an Integer (3). Recording just the first delivery hides the leak.
def asks : Lines
  | .yielded 0 0 => some [2]
  | _ => none

def first : Op := .block 1 0 [.known 2] (.known 0)
def second : Op := .block 2 0 [.known 3] (.known 0)

theorem mixed :
    Flow.leaks asks id [first] = [] ∧
    ⟨2, .yielded 0 0⟩ ∈ Flow.leaks asks id [first, second] ∧
    ¬ (run id id [first, second] ⊆ run id id [first]) := by
  refine ⟨by decide, by decide, fun h => ?_⟩
  have impossible := h (a := (⟨⟨2, .yielded 0 0⟩, 3⟩ : Arrival)) (by decide)
  exact absurd impossible (by decide)

-- A target name inside ExpectationTarget may shadow either sibling
-- class. Constructor selection and the class of its normal result
-- are separate obligations. The same issue applies to a rebound String
-- at a class guard. Re-read lookup at the use, including autoload.
def resolve (inner : Option Cls) (outer : Cls) := inner.getD outer

theorem target {inner : Option Cls} {outer result : Cls}
    (binding : inner = none ∨ inner = some outer)
    (constructor : result = resolve inner outer) : result = outer := by
  rcases binding with rfl | rfl <;> exact constructor

theorem shadowed : resolve (some 3) 2 ≠ 2 := by decide

-- A JSON object says nothing about its channel. Missing or nil is
-- permitted for an optional Hash. The class of a present field needs
-- independent evidence, including for false (1).
theorem channel : ¬ keeps (fun _ => some [0, 2]) ⟨⟨1, .returned 0⟩, 1⟩ :=
  fun h => absurd (h _ rfl) (by decide)

#print axioms classified
#print axioms mixed
#print axioms target
#print axioms shadowed
#print axioms channel
end Sigfactory.RuntimeLinks
