import RouteRecheck
import CallbackSnapshot

namespace EffectiveRoutes
open CallbackSnapshot RouteSnapshot RouteRecheck RouteCapture

def selected (e : Entry) (routes : Table) : Table :=
  routes.filter fun row => enabled row.1 e

theorem applies (e : Entry) (routes : Table) (source : Option Table)
    (ok : review source (some (selected e routes)) = .reused ∨
          review source (some (selected e routes)) = .renewed)
    (row) (known : row ∈ routes) (active : enabled row.1 e = true) :
    row.2 ≠ [] ∧ ∀ r ∈ row.2, ∀ q b,
      CallbackRoot.initialized [step (param r.2 q b)] = true := by
  obtain ⟨t, eq, _, allRows⟩ := (accepted _ _).mp ok
  cases eq
  have member : row ∈ selected e routes := List.mem_filter.mpr ⟨known, active⟩
  have h := allRows _ (List.mem_map_of_mem (f := fun x => x.2.map Prod.snd) member)
  constructor
  · intro empty
    exact h.1 (by simp [empty])
  · intro r hr
    exact h.2 _ (List.mem_map_of_mem hr)

#print axioms applies
end EffectiveRoutes
