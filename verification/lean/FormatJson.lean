import FormatRender
namespace Sigfactory.FormatJson
open ControllerRenders FormatRender FormatSelection

-- Effective JSON renderer, no callback. A normal encoding is supplied
-- only for non-String arguments. No assumption about its result type.
def source (arg encoded : Value) :=
  if isString arg then arg else encoded

def handler (arg encoded : Value) (h : Handler) : Handler :=
  { h with renderer := source arg encoded }

theorem obligation (arg encoded : Value) (h : Handler) :
    safe (source arg encoded) h.view h.priority =
      (isString arg || safe encoded h.view h.priority) := by
  cases arg <;> rfl

theorem json_normal (arms : List Arm) (args encoded : Nat → Value)
    (base : Nat → Handler) (key id : Nat)
    (checked : ∀ i ∈ arms.map Prod.snd, isString (args i) = true ∨
      safe (encoded i) (base i).view (base i).priority = true)
    (picked : select arms key = some id) (value : Value)
    (returned : run (handler (args id) (encoded id) (base id)) = .returns value) :
    isString value = true := by
  apply selected_normal arms (fun i => handler (args i) (encoded i) (base i)) key id _ picked value returned
  intro i mem
  change safe (source (args i) (encoded i)) (base i).view (base i).priority = true
  rw [obligation, Bool.or_eq_true]
  exact checked i mem

-- Falsey encoder output passes to the view. Truthy non-Strings win.
example : safe (source .nil_ .false_) (.string 2) .nil_ = true := by decide
example : safe (source .nil_ (.other 1)) (.string 2) .nil_ = false := by decide
#print axioms json_normal
end Sigfactory.FormatJson
