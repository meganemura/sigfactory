import MixinFootprint
import RestoreEntry

namespace Sigfactory.ConstructorRegion
open DispatchEffects MixinFootprint RestoreEntry

-- One protected owner. Rows include indirect effects, including hook entry.
-- A loader here models a restoration of the protected object itself.
structure Evidence where
  epoch : Nat
  roots : List String
  rows : List Row
  region : List String
  loaders : List Tree

def acceptsArgs (c : Evidence) (now : Nat) (extra : List Row) :=
  c.epoch == now && !c.roots.isEmpty && c.roots.all c.region.contains &&
  DispatchEffects.closed c.rows c.region && separate c.region extra &&
  c.loaders.all RestoreEntry.closed

theorem arguments {c now extra} (ok : acceptsArgs c now extra = true) :
    c.epoch = now ∧
    (∀ root ∈ c.roots, ¬ Reaches (c.rows ++ extra) root) ∧
    (∀ t ∈ c.loaders, ∀ xs, Runs t xs → args xs = []) := by
  simp only [acceptsArgs, Bool.and_eq_true, beq_iff_eq, List.all_eq_true] at ok
  obtain ⟨⟨⟨⟨⟨epoch, _⟩, inside⟩, graph⟩, away⟩, loaders⟩ := ok
  refine ⟨epoch, ?_, fun t ht => (closedExact t).mp (loaders t ht)⟩
  intro root hr
  exact safe _ _ _ _ graph away (by simpa using inside root hr)

-- Even a closed restoration tree can populate a field with ANY value.
theorem arbitraryField (t : Tree) (v : Nat) :
    ∃ xs, Runs t xs ∧ v ∈ fields xs := by
  induction t with
  | plain => exact ⟨_, .plain v, by simp [fields]⟩
  | unknown => exact ⟨_, .unknown [.restore v], by simp [fields]⟩
  | pair l r ih _ =>
    obtain ⟨xs, run, hit⟩ := ih
    obtain ⟨ys, tail⟩ := feasible r
    have append : ∀ zs, fields (zs ++ ys) = fields zs ++ fields ys := by
      intro zs
      induction zs with
      | nil => rfl
      | cons e es h => cases e <;> simp [fields, h]
    exact ⟨_, .pair run tail, by rw [append]; exact List.mem_append_left _ hit⟩

theorem noBypass (ts : List Tree) :
    (∀ t ∈ ts, ∀ xs, Runs t xs → fields xs = []) ↔ ts = [] := by
  cases ts with
  | nil => simp
  | cons t ts =>
    obtain ⟨xs, run, hit⟩ := arbitraryField t 0
    constructor
    · intro h
      rw [h t (by simp) xs run] at hit
      contradiction
    · intro h; contradiction

def acceptsBuild (c : Evidence) (now : Nat) (extra : List Row) :=
  acceptsArgs c now extra && c.loaders.isEmpty

theorem buildExact (c now extra) : acceptsBuild c now extra = true ↔
    acceptsArgs c now extra = true ∧
    (∀ t ∈ c.loaders, ∀ xs, Runs t xs → fields xs = []) := by
  rw [noBypass]
  simp [acceptsBuild]

#print axioms buildExact
#print axioms arguments
#print axioms noBypass
end Sigfactory.ConstructorRegion
