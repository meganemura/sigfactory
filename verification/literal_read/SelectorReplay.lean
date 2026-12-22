import CallerRoots

namespace LiteralRead.SelectorReplay
open Sigfactory.CallerRoots

-- Interpret atoms as selector ids and slots as parameter positions.
-- Newly discovered calls may supply both literal arguments and forwarding edges.
theorem add_calls (roots edges facts unknown targets)
    (prior : check roots edges facts unknown targets = true)
    (extra : List Fact) (links : List Edge) :
    check (roots ++ extra) (edges ++ links) facts unknown targets = true ↔
      closed extra links facts = true := by
  have more : ∀ rest seen, grounded roots edges seen rest = true →
      grounded (roots ++ extra) (edges ++ links) seen rest = true := by
    intro rest
    induction rest with
    | nil => simp [grounded]
    | cons p rest ih =>
      intro seen h
      obtain ⟨a,t⟩ := p
      simp only [grounded, Bool.and_eq_true, Bool.or_eq_true, List.contains_append,
        List.any_append] at h ⊢
      exact ⟨h.1.elim (fun m => .inl (.inl m)) (fun m => .inr (.inl m)), ih _ h.2⟩
  simp only [check, Bool.and_eq_true] at prior ⊢
  have keep := more _ _ prior.1.2
  have old := prior.2
  simp only [closed, List.all_append, Bool.and_eq_true] at old ⊢
  exact ⟨fun h => ⟨h.2.1.2,h.2.2.2⟩,
    fun h => ⟨⟨prior.1.1,keep⟩,⟨old.1,h.1⟩,⟨old.2,h.2⟩⟩⟩

-- A newly reachable unsafe selector must prevent reuse of a clean report.
theorem reject (roots edges facts unknown targets)
    (extra : List Fact) (links : List Edge) (slot bad : Nat)
    (clean : (slot,bad) ∉ facts)
    (reach : Flow (roots ++ extra) (edges ++ links) (slot,bad)) :
    check (roots ++ extra) (edges ++ links) facts unknown targets = false := by
  cases h : check (roots ++ extra) (edges ++ links) facts unknown targets with
  | false => rfl
  | true => exact (clean ((exactFlow _ _ _ _ _ h _).mpr reach)).elim

-- Slot 0 feeds slot 1. Atom 0 is new, atom 1 is allocate.
#guard check [(0,0)] [(0,1)] [(0,0),(1,0)] [] [1]
#guard !check [(0,0),(0,1)] [(0,1)] [(0,0),(1,0)] [] [1]
#guard check [(0,0),(1,0)] [(0,1),(1,0)] [(0,0),(1,0)] [] [1]
#guard !check [(0,0)] [(0,1)] [(0,0),(1,0)] [1] [1]
#print axioms add_calls
#print axioms reject
end LiteralRead.SelectorReplay
