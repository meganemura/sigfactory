-- Compare a parsed FormatArms union with all registered normal results.
import FormatSelection
namespace Sigfactory.FormatOutput
open FormatSelection

def accepts (arms : List Arm) (tags : List Nat) :=
  !arms.isEmpty && arms.all (fun a => tags.contains a.2)

theorem normal (arms : List Arm) (tags : List Nat) (key t : Nat)
    (ok : accepts arms tags = true) (selected : select arms key = some t) :
    t ∈ tags := by
  obtain ⟨a, mem, rfl⟩ := List.mem_map.mp (covered _ _ _ selected)
  exact List.contains_iff_mem.mp (List.all_eq_true.mp (Bool.and_eq_true_iff.mp ok).2 a mem)

-- A shadowed handler may be included even though it can never win.
example : accepts [(1,1),(1,2)] [1] = false ∧ select [(1,1),(1,2)] 1 = some 1 := by decide

#print axioms normal
end Sigfactory.FormatOutput
