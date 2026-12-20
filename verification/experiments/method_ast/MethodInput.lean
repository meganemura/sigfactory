import LocalInput

namespace MethodInput
open CallerInput OwnedDispatch Lookup

-- A normal result slice. Keys identify indexed definitions in one snapshot.
inductive Body where
  | localFlow (p : LocalInput.Flow)
  | choice (left right : Body)
  | call (key : Nat) (callee : Body)

inductive Returns (str : Nat → Prop) : Body → Nat → Prop where
  | leaf {p obj} (h : LocalInput.Reaches str p obj) : Returns str (.localFlow p) obj
  | left {a obj} (b) (h : Returns str a obj) : Returns str (.choice a b) obj
  | right {b obj} (a) (h : Returns str b obj) : Returns str (.choice a b) obj
  | invoke {key body obj} (dispatch : Evidence) (hit : check dispatch key = true)
      (run : Returns str body obj) : Returns str (.call key body) obj

def Safe (body : Body) := ∀ (str : Nat → Prop) (obj : Nat), Returns str body obj → str obj

theorem leaf (p : LocalInput.Flow) (ok : LocalInput.known p = true) :
    Safe (.localFlow p) := by
  intro str obj h
  cases h with
  | leaf run => exact LocalInput.soundLocal run ok

theorem both {a b : Body} (l : Safe a) (r : Safe b) : Safe (.choice a b) := by
  intro str obj h
  cases h with
  | left _ run => exact l str obj run
  | right _ run => exact r str obj run

theorem reuse (key : Nat) {body : Body} (callee : Safe body) : Safe (.call key body) := by
  intro str obj h
  cases h with
  | invoke dispatch hit run =>
    exact forwarded (e := ⟨dispatch, obj, obj⟩) (id := key)
      (by simp [acceptsEdge, hit]) str (fun _ => callee str obj run)

theorem deliver {body : Body} (proof : Safe body) (args : List Argument) (i : Nat)
    (slot : args[i]? = some .result) (str : Nat → Prop) (obj : Nat) (others : Nat → Nat)
    (run : Returns str body obj) :
    (args.map (value obj others))[i]? = some obj ∧ str obj :=
  ⟨by simp [List.getElem?_map, slot, value], proof str obj run⟩

#print axioms reuse
#print axioms deliver
end MethodInput
