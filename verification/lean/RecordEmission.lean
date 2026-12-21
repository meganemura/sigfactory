-- Connect logical contract keys to physical declarations in a generated
-- class and its explicitly included, non-generic record interface.
import RegistryArguments

namespace Withdrawal.RecordEmission
open Candidates

structure Route where
  owner : String
  method : String

def logical (r : Route) := r.owner ++ "#" ++ r.method
def target (r : Route) := r.owner ++ "::_Record"
def physical (r : Route) := target r ++ "#" ++ r.method

structure Layout where
  -- Absolute, argument-free includes directly in generated classes.
  includes : String → List String
  interfaces : List String
  raw : String → List Emission.Overloads

def linked (l : Layout) (r : Route) : Prop :=
  (l.includes r.owner).count (target r) = 1 ∧
  l.interfaces.count (target r) = 1 ∧
  l.raw (logical r) = []

def checkOn (l : Layout) (e : Emission.Evidence) (routes : List Route) :=
  routes.all fun r =>
    (l.includes r.owner).count (target r) == 1 &&
    l.interfaces.count (target r) == 1 &&
    l.raw (logical r) == [] &&
    e.written (logical r) == l.raw (physical r) &&
    (l.raw (physical r)).length == 1

theorem correspondence (l : Layout) (e : Emission.Evidence) (routes : List Route)
    (h : checkOn l e routes = true) :
    ∀ r ∈ routes, linked l r ∧ e.written (logical r) = l.raw (physical r) ∧
      (l.raw (physical r)).length = 1 := by
  simp only [checkOn, List.all_eq_true, Bool.and_eq_true, beq_iff_eq, and_assoc] at h
  simpa only [linked, and_assoc] using h

-- An ordinary contract contributes its parsed signature. A Registry
-- contract contributes the exact ordered arms of its checked builder.
theorem verified (c : Context) (rs : List Row) (g : Graph) (e : Emission.Evidence)
    (initial out direct results : Keys) (result : RegistryResults.ResultOf)
    (xs : List RegistryShape.Entry) (l : Layout) (routes : List Route)
    (h : checks c rs g initial = true)
    (em : Emission.checkOn g e initial out direct = true)
    (reg : RegistryResults.checkOn g e result results = true)
    (shapes : RegistryShape.checkAll e out results xs = true)
    (links : checkOn l e routes = true) :
    Greatest g initial out ∧
    ∀ r ∈ routes, logical r ∈ out → logical r ∉ e.declared →
      (logical r ∈ direct ∨ ∃ x ∈ xs, RegistryShape.key x = logical r) →
      linked l r ∧ ∃ row ∈ rs, Authorized c row ∧ row.key = logical r ∧
        (l.raw (physical r) = [e.parse (Candidates.assembled (Candidates.held c rs) (logical r) row.signature)] ∨
         ∃ x ∈ xs, RegistryShape.key x = logical r ∧
           l.raw (physical r) = [(RegistryShape.rule x.kind).overloads x.model] ∧
           ∃ sig t, e.parse (Candidates.assembled (Candidates.held c rs) (logical r) row.signature) = [sig] ∧ result sig = some t ∧
             ∀ arm ∈ (RegistryShape.rule x.kind).overloads x.model, result arm = some t) := by
  obtain ⟨best, exactArms⟩ := RegistryShape.verified c rs g e initial out direct results result xs h em reg shapes
  refine ⟨best, ?_⟩
  intro r routed kept own path
  obtain ⟨link, same, _⟩ := correspondence l e routes links r routed
  refine ⟨link, ?_⟩
  rcases path with plain | ⟨x, member, key⟩
  · obtain ⟨row, hr, ok, name, output⟩ :=
      (Candidates.verified_on c rs g e initial out direct h em).2.2 _ plain kept own
    exact ⟨row, hr, ok, name, .inl (same.symm.trans output)⟩
  · obtain ⟨_, _, output, row, hr, ok, name, evidence⟩ := exactArms x member
    rw [key] at output name evidence
    exact ⟨row, hr, ok, name, .inr ⟨x, member, key, same.symm.trans output, evidence⟩⟩

-- The arm count from the column-value model applies to the physical
-- definition, even though the contract key belongs to the class.
open RegistryShape in
theorem routed_column_values (l : Layout) (e : Emission.Evidence) (routes : List Route)
    (out results : Keys) (xs : List Entry) (m : Model)
    (types : List (String × String)) (touch : Bool)
    (links : checkOn l e routes = true)
    (shapes : checkAll e out results xs = true)
    (route : ⟨m.owner, "update_columns"⟩ ∈ routes)
    (entry : ⟨m, .updateColumns types touch⟩ ∈ xs) :
    ∃ arms, l.raw (m.owner ++ "::_Record#update_columns") = [arms] ∧
      arms = assignmentArms (columnValueFields m types touch) "bool" ∧
      arms.length = (if (columnValueFields m types touch).isEmpty then 2 else 3) := by
  have same := (correspondence l e routes links _ route).2.1
  have exactOutput := ((checkAll_iff ..).mp shapes _ entry).2.2.2
  refine ⟨(updateColumns types touch).overloads m, ?_, rfl, updateColumns_arm_count m types touch⟩
  simpa [physical, target, logical, key, rule, updateColumns, String.append_assoc] using
    same.symm.trans exactOutput

-- Even identical signatures are insufficient if the edge is wrong.
private def exampleOK (includes interfaces : List String)
    (direct emitted : List Emission.Overloads) : Bool :=
  let r : Route := ⟨"Item", "save"⟩
  let l : Layout := ⟨fun owner => if owner == "Item" then includes else [], interfaces,
    fun k => if k == "Item::_Record#save" then emitted else direct⟩
  let e : Emission.Evidence := ⟨fun _ => [], [], fun _ => [["sig"]], fun _ => []⟩
  checkOn l e [r]

private def iface := ["Item::_Record"]
#guard exampleOK iface iface [] [["sig"]]
#guard !exampleOK [] iface [] [["sig"]]
#guard !exampleOK ["Other::_Record"] iface [] [["sig"]]
#guard !exampleOK (iface ++ iface) iface [] [["sig"]]
#guard !exampleOK iface [] [] [["sig"]]
#guard !exampleOK iface (iface ++ iface) [] [["sig"]]
#guard !exampleOK iface iface [["sig"]] [["sig"]]
#guard !exampleOK iface iface [] []
#guard !exampleOK iface iface [] [["sig"], ["sig"]]
#guard !exampleOK iface iface [] [["changed"]]

end Withdrawal.RecordEmission
