import MixinCapture
namespace Sigfactory.MixinTickets
open MixinSamples

-- Tickets are issued before the collector and attached at entry.
abbrev Entry := Nat × Sample

def accepts (k : Key) (tickets : List Nat) (expected : Pair) (rows : List Entry) :=
  decide tickets.Nodup && decide (rows.map Prod.fst = tickets) &&
  check k tickets.length expected (rows.map Prod.snd)

theorem witnessed {k tickets expected rows} (ok : accepts k tickets expected rows = true)
    (actual : Nat → Pair)
    (faithful : ∀ e ∈ rows, e.2.observed = some (actual e.1)) :
    tickets ≠ [] ∧ (rows.map Prod.fst).Nodup ∧
    ∀ id ∈ tickets, actual id = expected := by
  simp only [accepts, Bool.and_eq_true, decide_eq_true_eq, exactLog] at ok
  obtain ⟨⟨unique, ids⟩, _, ne, all⟩ := ok
  rw [← ids]
  refine ⟨by simpa using ne, ids.symm ▸ unique, ?_⟩
  intro id seen
  obtain ⟨e, he, rfl⟩ := List.mem_map.mp seen
  exact Option.some.inj ((faithful e he).symm.trans (all e.2 (List.mem_map_of_mem he)).2)

theorem balanced {k tickets expected rows}
    (dup : ¬ (List.map (@Prod.fst Nat Sample) rows).Nodup) :
    accepts k tickets expected rows = false := by
  cases h : accepts k tickets expected rows with
  | false => rfl
  | true =>
    simp only [accepts, Bool.and_eq_true, decide_eq_true_eq] at h
    exact False.elim (dup (h.1.2.symm ▸ h.1.1))

#print axioms witnessed
#print axioms balanced
end Sigfactory.MixinTickets
