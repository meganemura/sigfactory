namespace BaselineCounts

-- One baseline key. Each original site emitted at least one row.
structure History where
  sites : Nat
  extra : Nat
  inhabited : extra > 0 → sites > 0

def saved (h : History) := h.sites + h.extra

-- Current sites are counted once. How many exceed the original allowance?
def visible (h : History) (current : Nat) := current - h.sites

-- Even one extra row is enough to defeat exact recovery for every count ≥ 2.
theorem ambiguous (n : Nat) (recover : Nat → Nat → Nat) :
    ∃ h : History, saved h = n + 2 ∧ h.extra ≤ 1 ∧
      recover (saved h) (n + 2) ≠ visible h (n + 2) := by
  by_cases e : recover (n + 2) (n + 2) = 0
  · refine ⟨⟨n + 1, 1, by omega⟩, rfl, by simp, ?_⟩
    change recover (n + 2) (n + 2) ≠ n + 2 - (n + 1)
    omega
  · refine ⟨⟨n + 2, 0, by omega⟩, rfl, by simp, ?_⟩
    change recover (n + 2) (n + 2) ≠ n + 2 - (n + 2)
    omega

-- A bound on extra rows gives an interval, without assuming all sites repeat.
theorem bounds (h : History) (current budget : Nat) (cap : h.extra ≤ budget) :
    current - saved h ≤ visible h current ∧
    visible h current ≤ current - max (min (saved h) 1) (saved h - budget) := by
  have := h.inhabited
  unfold visible saved
  omega

theorem exact_if_known (h : History) (current : Nat) :
    current - (saved h - h.extra) = visible h current := by
  unfold saved visible
  omega

end BaselineCounts
