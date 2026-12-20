import RegistryColumn

namespace Withdrawal.RegistryShape

theorem columnNames_iff (m : Model) (n : String) :
    n ∈ columnNames m ↔ n ∈ m.columns ∨
      (n ∉ m.columns ++ m.virtuals ∧ ∃ target ∈ m.columns, (n, target) ∈ m.aliases) := by
  simp only [columnNames, List.mem_append, List.mem_filterMap]
  constructor
  · rintro (h | ⟨⟨name, target⟩, hmem, hif⟩)
    · exact Or.inl h
    · split at hif
      · next hcond =>
        simp only [Option.some.injEq] at hif
        subst hif
        exact Or.inr ⟨hcond.2, target, hcond.1, hmem⟩
      · simp at hif
  · rintro (h | ⟨hnot, target, ht, hmem⟩)
    · exact Or.inl h
    · exact Or.inr ⟨(n, target), hmem, by simp [ht, hnot]⟩

-- Alias of a stored column is included.
#guard "public_code" ∈ columnNames ⟨"Item", ["id", "code"], ["temp"], [("public_code", "code")]⟩

-- Alias targeting a virtual-only attribute is excluded.
#guard "fake" ∉ columnNames ⟨"Item", ["id"], ["temp"], [("fake", "temp")]⟩

-- Alias shadowed by a virtual attribute name is excluded.
#guard "temp" ∉ columnNames ⟨"Item", ["id"], ["temp"], [("temp", "id")]⟩

-- Real column whose name also occurs in aliases remains included.
#guard "id" ∈ columnNames ⟨"Item", ["id", "code"], [], [("id", "code")]⟩

end Withdrawal.RegistryShape
