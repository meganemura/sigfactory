import RegistryResults
namespace Withdrawal.EmissionScope

-- The output checker must account for every undeclared survivor.
def complete (out declared direct registry : Keys) : Bool :=
  out.all fun k => decide (k ∈ declared ∨ k ∈ direct ∨ k ∈ registry)

theorem exact (out declared direct registry : Keys) :
    complete out declared direct registry = true ↔
      ∀ k ∈ out, k ∉ declared → k ∈ direct ∨ k ∈ registry := by
  simp only [complete, List.all_eq_true, decide_eq_true_eq]
  constructor
  · intro h k hk hd
    exact (h k hk).resolve_left hd
  · intro h k hk
    by_cases hd : k ∈ declared
    · exact .inl hd
    · exact .inr (h k hk hd)

theorem unique (g : Graph) (e : Emission.Evidence) (result : RegistryResults.ResultOf)
    (initial out direct registry : Keys)
    (scope : complete out e.declared direct registry = true)
    (em : Emission.checkOn g e initial out direct = true)
    (reg : RegistryResults.checkOn g e result registry = true) :
    ∀ k ∈ out, k ∉ e.declared → (e.written k).length = 1 := by
  intro k hk hd
  rcases (exact _ _ _ _).mp scope k hk hd with d | r
  · simp only [Emission.checkOn, Bool.and_eq_true, List.all_eq_true, beq_iff_eq] at em
    simp [em.2 k d, Emission.expected, hk, hd]
  · simp only [RegistryResults.checkOn, List.all_eq_true] at reg
    obtain ⟨_, _, _, _, _, written, _⟩ := RegistryResults.preserves_sound _ _ _ (reg k r)
    simp [written]

#guard !complete ["missing"] [] [] []
#guard !complete ["a", "b"] [] ["a", "a"] []
#guard complete ["a", "b", "c"] ["a"] ["b"] ["c"]
end Withdrawal.EmissionScope
