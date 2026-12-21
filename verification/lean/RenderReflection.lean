import SelectorBound

namespace Sigfactory.RenderReflection
open Lookup PartialLookup SendLookup

-- names overapproximates the suffixes of all passing reflection keys.
-- IDs in approved have independent effect certificates for this receiver.
def accepts (pin : Nat) (send : Snapshot) (names : List String)
    (targets : String → Snapshot) (approved : List Nat) : Bool :=
  classify pin send == .primitive && names.all fun n =>
    match winner (targets n) with
    | some id => approved.contains id
    | none => false

theorem guarded {pin send names targets approved}
    (ok : accepts pin send names targets approved = true)
    {pre checked actual : String}
    (hit : pre ++ checked ∈ names.map (fun n => pre ++ n))
    {ys zs : List Slot} (sf : Fits send ys)
    (stable : resolve ys = some pin → actual = checked)
    (tf : Fits (targets actual) zs) :
    actual ∈ names ∧ ∃ id ∈ approved, resolve zs = some id := by
  simp only [accepts, Bool.and_eq_true, beq_iff_eq] at ok
  obtain ⟨prim, all⟩ := ok
  have eq := stable ((SendLookup.precise pin send).mp prim ys sf)
  obtain ⟨n, mem, h⟩ := List.mem_map.mp hit
  have same : n = checked := by simpa using h
  have selected : actual ∈ names := by rw [eq, ← same]; exact mem
  refine ⟨selected, ?_⟩
  have good := List.all_eq_true.mp all actual selected
  cases win : winner (targets actual) with
  | none => simp [win] at good
  | some id =>
    exact ⟨id, by simpa [win] using good, PartialLookup.sound tf win⟩

#print axioms guarded
end Sigfactory.RenderReflection
