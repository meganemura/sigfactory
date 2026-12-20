import NewBinding

namespace Sigfactory.ConstructorWitness
open NewBinding

-- CodeTriage b1041cb, GitBranchnameGenerator#initialize.
def caller : Site := ⟨0, ["username", "doc_path"], false⟩
def other : List Site :=
  [⟨0, ["repo"], false⟩, ⟨1, [], false⟩, ⟨0, [], false⟩, ⟨2, [], false⟩]
def pos : Shape := ⟨0, 0, false, 0⟩
def kw : Keywords := .named ["username", "doc_path"] [] false

theorem selected : candidates true pos kw (caller :: other) = [caller] := by
  rfl

-- Source values and ordinary construction are supplied by the caller
-- analysis. No conclusion about classes outside this inventory.
theorem inputs {V : Type} (nullableString : V → Prop)
    (enters : Site → V → V → Prop)
    (inventory : ∀ c u d, enters c u d → c ∈ caller :: other)
    (ordinary : ∀ c u d, enters c u d → Binds pos kw c.count c.keys)
    (source : ∀ u d, enters caller u d → nullableString u ∧ nullableString d)
    (c : Site) (u d : V) (h : enters c u d) :
    nullableString u ∧ nullableString d := by
  have mem := covers true pos kw (caller :: other) (fun a => enters a u d)
    (fun a => inventory a u d) (fun a _ _ => ordinary a u d) c h
  rw [selected, List.mem_singleton] at mem
  exact source u d (mem ▸ h)

end Sigfactory.ConstructorWitness
