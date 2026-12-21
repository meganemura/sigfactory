import FormatSelection
import ControllerRenders

namespace Sigfactory.FormatRender
open ControllerRenders FormatSelection

-- Check only the source that wins the Ruby || chain.
def safe (r v p : Value) : Bool :=
  if truthy r then isString r else if truthy v then isString v else allowed p

theorem exact_body (r v p : Value) :
    isString (renderToBody r v p) = safe r v p := by
  cases r <;> cases v <;> cases p <;>
    rfl

structure Handler where
  chain : List Bool
  stops : Bool
  renderer : Value
  view : Value
  priority : Value

def run (h : Handler) :=
  forwards h.chain (render h.stops (renderToBody h.renderer h.view h.priority))

-- Second component is now a handler ID, not a return type.
theorem selected_normal (arms : List Arm) (handlers : Nat → Handler) (key id : Nat)
    (checked : ∀ i ∈ arms.map Prod.snd, safe (handlers i).renderer
      (handlers i).view (handlers i).priority = true)
    (picked : select arms key = some id) (value : Value)
    (returned : run (handlers id) = .returns value) :
    isString value = true := by
  have inner := forwards_give_the_inner_result (handlers id).chain _ value returned
  rw [render_gives_what_it_assigned (handlers id).stops _ value inner, exact_body]
  exact checked id (covered _ _ _ picked)

example : safe (.string 1) .stream (.other 2) = true := by decide
example : safe .nil_ .stream (.string 1) = false := by decide
#print axioms exact_body
#print axioms selected_normal
end Sigfactory.FormatRender
