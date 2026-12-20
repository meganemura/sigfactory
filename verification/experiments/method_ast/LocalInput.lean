import CallerInput

namespace LocalInput
open CallerInput Lookup OwnedDispatch

-- Slice the execution prefix for one local. A store replaces the prior
-- value even when the new value has no reviewed contract.
inductive Flow where
  | entry
  | store (prior : Flow) (id : Nat)
  | branch (yes no : Flow)

def known : Flow → Bool
  | .entry => false
  | .store _ id => id == 2 || id == 4 || id == 6
  | .branch y n => known y && known n

-- Normal exits. Unknown stores admit arbitrary objects. Each reviewed
-- store needs its own dispatch and normal return facts on the taken path.
inductive Reaches (str : Nat → Prop) : Flow → Nat → Prop where
  | initial (obj) : Reaches str .entry obj
  | unknown {p old} (prev : Reaches str p old) (obj) : Reaches str (.store p 0) obj
  | result {p old id obj} (prev : Reaches str p old) (e : Evidence)
      (winner : check e id = true) (contract : resolve e.chain = some id → str obj) :
      Reaches str (.store p id) obj
  | yes {y obj} (n) (h : Reaches str y obj) : Reaches str (.branch y n) obj
  | no {n obj} (y) (h : Reaches str n obj) : Reaches str (.branch y n) obj

theorem soundLocal {str p obj} (run : Reaches str p obj) (ok : known p = true) : str obj := by
  induction run with
  | initial => contradiction
  | unknown => contradiction
  | @result p old id obj _ e winner contract _ =>
    exact forwarded (id := id) (e := ⟨e, obj, obj⟩)
      (by simp [acceptsEdge, winner]) str contract
  | yes _ _ ih => exact ih (Bool.and_eq_true_iff.mp ok).1
  | no _ _ ih => exact ih (Bool.and_eq_true_iff.mp ok).2

theorem argument (p : Flow) (args : List Argument) (i : Nat)
    (ok : known p = true) (slot : args[i]? = some .result)
    (str : Nat → Prop) (obj : Nat) (others : Nat → Nat) (run : Reaches str p obj) :
    (args.map (value obj others))[i]? = some obj ∧ str obj := by
  exact ⟨by simp [List.getElem?_map, slot, value], soundLocal run ok⟩

example : known (.branch (.store .entry 2) (.store .entry 6)) = true := by decide
example : known (.branch (.store .entry 2) (.store (.store .entry 2) 0)) = false := by decide
example : known (.store (.store .entry 0) 4) = true := by decide
-- A possible non-String exit after only one arm overwrites the value.
example (p : Flow) (run : Reaches (fun n => n = 1) p 1) :
    ∃ obj, Reaches (fun n => n = 1) (.branch p (.store p 0)) obj ∧ obj ≠ 1 :=
  ⟨0, .no p (.unknown run 0), by decide⟩

#print axioms argument
end LocalInput
