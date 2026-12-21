import EvidenceBinding
namespace Sigfactory.CallAnchor
open EvidenceBinding

-- Intern path, selector and complete normalized expression range as key.
-- Syntax requires one occurrence. Many observations may describe it.
def accepts (syntaxRows observations : Rows) (key expected : Nat) : Bool :=
  let seen := bucket observations key
  (bucket syntaxRows key).length == 1 && !seen.isEmpty && seen.all (· == expected)

theorem consensus (sites obs : Rows) (k expected : Nat)
    (ok : accepts sites obs k expected = true) :
    (∃ x, bucket sites k = [x]) ∧ (k,expected) ∈ obs ∧
    ∀ t, (k,t) ∈ obs → t = expected := by
  simp only [accepts, Bool.and_eq_true, beq_iff_eq, Bool.not_eq_true', List.all_eq_true] at ok
  obtain ⟨⟨one, nonempty⟩, all⟩ := ok
  refine ⟨List.length_eq_one_iff.mp one, ?_, ?_⟩
  · cases h : bucket obs k with
    | nil => simp [h] at nonempty
    | cons x xs =>
      have mem : x ∈ bucket obs k := by simp [h]
      have eq := all x mem
      obtain ⟨⟨i,t⟩, m, rfl⟩ := List.mem_map.mp mem
      obtain ⟨m, e⟩ := List.mem_filter.mp m
      simp at e eq
      subst i t
      exact m
  · intro t mem
    exact all t (List.mem_map.mpr ⟨(k,t), List.mem_filter.mpr ⟨mem, by simp⟩, rfl⟩)

#print axioms consensus
end Sigfactory.CallAnchor
