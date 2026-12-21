-- The RBS parser supplies result projections of canonical method types.
-- Missing projections (including open overload tails) cannot witness equality.
import Candidates

namespace Withdrawal.RegistryResults
open Candidates

abbrev ResultOf := String → Option String

def preserves (result : ResultOf) (source : Emission.Overloads)
    (written : List Emission.Overloads) : Bool :=
  match source, written with
  | [contract], [first :: rest] =>
    (result contract).any fun t => (first :: rest).all fun sig => result sig == some t
  | _, _ => false

-- Neither an absent projection nor an empty list can pass vacuously.
#guard !preserves some ["r"] []
#guard !preserves some ["r"] [[]]
#guard !preserves some ["r"] [["r"], ["r"]]
#guard !preserves (fun _ => none) ["r"] [["r"]]
#guard !preserves (fun s => if s == "..." then none else some s) ["r"] [["r", "..."]]

theorem preserves_sound (result : ResultOf) (source : Emission.Overloads)
    (written : List Emission.Overloads) (h : preserves result source written = true) :
    ∃ contract first rest t, source = [contract] ∧ written = [first :: rest] ∧
      result contract = some t ∧ ∀ sig ∈ first :: rest, result sig = some t := by
  unfold preserves at h
  split at h
  · rename_i contract first rest
    cases ht : result contract with
    | none => simp [ht] at h
    | some t =>
      refine ⟨contract, first, rest, t, rfl, rfl, ht, ?_⟩
      simpa [ht] using h
  · contradiction

def checkOn (g : Graph) (e : Emission.Evidence) (result : ResultOf) (scope : Keys) :=
  scope.all fun k => preserves result (e.parse (g.signature k)) (e.written k)

theorem verified_on (c : Context) (rs : List Row) (g : Graph) (e : Emission.Evidence)
    (initial out direct scope : Keys) (result : ResultOf)
    (h : checks c rs g initial = true)
    (em : Emission.checkOn g e initial out direct = true)
    (reg : checkOn g e result scope = true) :
    Greatest g initial out ∧
    ∀ k ∈ scope, k ∈ out → k ∉ e.declared →
      ∃ r ∈ rs, Authorized c r ∧ r.key = k ∧
        ∃ contract first rest t, e.parse (Candidates.assembled (Candidates.held c rs) k r.signature) = [contract] ∧
          e.written k = [first :: rest] ∧ result contract = some t ∧
          ∀ sig ∈ first :: rest, result sig = some t := by
  obtain ⟨table, best, _⟩ := Candidates.verified_on c rs g e initial out direct h em
  refine ⟨best, ?_⟩
  intro k insideScope hk _
  obtain ⟨r, b, l, eq, key, ok, sig, _⟩ := table.1 k (best.1 hk)
  refine ⟨r, by rw [eq]; simp, ok, key, ?_⟩
  simp only [checkOn, List.all_eq_true] at reg
  simpa [sig] using preserves_sound _ _ _ (reg k insideScope)

end Withdrawal.RegistryResults
