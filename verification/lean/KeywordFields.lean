import KeywordHash

namespace Sigfactory.KeywordFields
open KeywordHash

structure Call where
  names : List Nat
  initial : Nat → Nat
  writes : Nat → List Nat

def get (c : Call) (key : Nat) :=
  (pack c.names c.initial c.writes).bind (fun entries => entries.lookup key)

-- Only successfully bound implicit packets contribute to the field union.
def infer (calls : List Call) (key : Nat) (tag : Nat → Nat) :=
  if calls.isEmpty || !calls.all (fun c => c.names.contains key) then none
  else some (calls.map (fun c => tag (KeywordPacket.current c.initial c.writes key)))

theorem field (c key) : get c key =
    if key ∈ c.names then some (KeywordPacket.current c.initial c.writes key) else none :=
  KeywordHash.lookup _ _ _ _

theorem principal (calls key tag allowed) :
    (∃ tags, infer calls key tag = some tags ∧ tags ⊆ allowed) ↔
    calls ≠ [] ∧ ∀ c ∈ calls, ∃ v, get c key = some v ∧ tag v ∈ allowed := by
  simp [infer, List.subset_def, field]
  constructor
  · rintro ⟨_, ⟨⟨ne, present⟩, rfl⟩, sub⟩
    exact ⟨ne, fun c hc => ⟨_, ⟨present c hc, rfl⟩, sub (List.mem_map_of_mem hc)⟩⟩
  · rintro ⟨ne, all⟩
    refine ⟨_, ⟨⟨ne, fun c hc => ?_⟩, rfl⟩, ?_⟩
    · obtain ⟨_, ⟨hit, _⟩, _⟩ := all c hc
      exact hit
    · intro t ht
      obtain ⟨c, hc, rfl⟩ := List.mem_map.mp ht
      obtain ⟨_, ⟨_, rfl⟩, ok⟩ := all c hc
      exact ok

#print axioms principal
end Sigfactory.KeywordFields
