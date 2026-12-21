import MixinSamples

namespace Sigfactory.MixinCapture
open MixinSamples

-- Reserve in entry order. An unresolved entry retains its index.
def encode (k : Key) (events : List (Option Pair)) :=
  events.zipIdx.map (fun p => Sample.mk k p.2 p.1)

theorem complete (k events target) :
    check k events.length target (encode k events) = true ↔
      events ≠ [] ∧ ∀ e ∈ events, e = some target := by
  rw [exactLog]
  have ids : (encode k events).map Sample.index = List.range events.length := by
    simp [encode, List.map_map, Function.comp_def, List.range_eq_range']
  have obs : (encode k events).map Sample.observed = events := by
    simp [encode, List.map_map, Function.comp_def]
  have keys : ∀ s ∈ encode k events, s.key = k := by
    simp only [encode, List.forall_mem_map, implies_true]
  have nonempty : encode k events ≠ [] ↔ events ≠ [] := by simp [encode]
  rw [ids, nonempty]
  constructor
  · rintro ⟨_, ne, all⟩
    refine ⟨ne, ?_⟩
    rw [← obs, List.forall_mem_map]
    exact fun s hs => (all s hs).2
  · rintro ⟨ne, all⟩
    refine ⟨rfl, ne, fun s hs => ⟨keys s hs, all _ ?_⟩⟩
    rw [← obs]
    exact List.mem_map_of_mem hs

-- Delivery may drop any subsequence. Count is reserved before delivery.
theorem delivery (k events target rows)
    (ordered : List.Sublist rows (encode k events)) :
    check k events.length target rows = true ↔
      rows = encode k events ∧ events ≠ [] ∧ ∀ e ∈ events, e = some target := by
  constructor
  · intro h
    have len := congrArg List.length ((exactLog ..).mp h).1
    simp at len
    have eq := ordered.eq_of_length (by simp [encode, len])
    exact ⟨eq, (complete ..).mp (eq ▸ h)⟩
  · rintro ⟨rfl, ok⟩
    exact (complete ..).mpr ok

#print axioms delivery
end Sigfactory.MixinCapture
