import FinderConstant
import Super

namespace FinderDispatch
open Lookup SuperLookup

-- IDs 1 and 2 are pinned definitions, 0 is an unreviewed definition.
-- The second slot is the observed super_method, even on fast-path hits.
def acceptsPair (first fallback : Slot) :=
  path (· == 1) [first, fallback] == some [1, 2]

theorem pair (first fallback : Slot) :
    acceptsPair first fallback = true ↔
      resolve [first, fallback] = some 1 ∧ target [first, fallback] 0 = some 2 := by
  cases first <;> cases fallback <;>
    simp [acceptsPair, path, resolve, target] <;> (repeat' split) <;> simp_all <;> omega

theorem dispatch {evidence chains start model}
    (fit : FinderConstant.fits evidence chains)
    (hit : FinderConstant.check evidence start = some model)
    (methods : Nat → Slot × Slot)
    (ok : acceptsPair (methods model).1 (methods model).2 = true) :
    FinderConstant.walk chains start = some model ∧
    resolve [(methods model).1, (methods model).2] = some 1 ∧
    target [(methods model).1, (methods model).2] 0 = some 2 :=
  ⟨FinderConstant.sound fit hit, (pair _ _).mp ok⟩

#print axioms dispatch
end FinderDispatch
