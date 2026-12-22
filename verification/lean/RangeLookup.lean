import RangeOverloads

namespace Sigfactory.RangeLookup
open MapResults

-- One lookup dependency (e.g. Time.at). An event either preserves its
-- definition, changes it, or leaves the new definition unknown.
inductive Change where
  | same
  | replace (version : Nat)
  | unknown

def update (v : Option Nat) : Change → Option Nat
  | .same => v
  | .replace w => some w
  | .unknown => none

structure Step where
  prior : List Change
  exit : Exit

-- Check every invocation, including the first, after intervening effects.
def accepts (reviewed : Nat) (current : Option Nat) : List Step → Bool
  | [] => true
  | s :: rest =>
    let v := s.prior.foldl update current
    v == some reviewed && accepts reviewed v rest

def versions (current : Option Nat) : List Step → List (Option Nat × Exit)
  | [] => []
  | s :: rest =>
    let v := s.prior.foldl update current
    (v, s.exit) :: versions v rest

theorem exact (id current steps) :
    accepts id current steps = true ↔
      ∀ pair ∈ versions current steps, pair.1 = some id := by
  induction steps generalizing current with
  | nil => simp [accepts, versions]
  | cons s rest ih => simp [accepts, versions, ih]

theorem mapped (id current steps) (stable : accepts id current steps = true)
    (alts n target) (ok : RangeOverloads.check alts n target = true)
    (hasType : String → Nat → Prop)
    (contract : ∀ pair ∈ versions current steps, pair.1 = some id →
      match pair.2 with
      | .emit v => ∃ a ∈ alts, Accepts (RangeOverloads.shape a) n ∧ hasType a.result v
      | .stop _ => False
      | .raiseError _ => True) :
    valid (hasType target) (run ((versions current steps).map Prod.snd)) := by
  apply RangeOverloads.mapped alts n target ok
  intro e mem
  obtain ⟨p, hp, rfl⟩ := List.mem_map.mp mem
  exact contract p hp ((exact id current steps).mp stable p hp)

#guard !accepts 1 (some 1) [⟨[], .emit 2⟩, ⟨[.unknown], .emit 3⟩]
#guard !accepts 1 (some 1) [⟨[.replace 2], .emit 3⟩, ⟨[.replace 1], .emit 4⟩]
#print axioms mapped
end Sigfactory.RangeLookup
