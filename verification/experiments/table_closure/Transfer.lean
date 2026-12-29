-- Abstract only the handoff. The Ruby execution and the producer's contract
-- must be established separately. In particular a hash can change after pack.
namespace TableClosure.Transfer

variable {K V T X : Type}
abbrev Row (K V : Type) := K → Option V
abbrev Schema (K T : Type) := K → Option T

def Fits (has : V → T → Prop) (s : Schema K T) (row : Row K V) :=
  ∀ k t, s k = some t → ∃ v, row k = some v ∧ has v t

def Preserves (s : Schema K T) (before after : Row K V) :=
  ∀ k t, s k = some t → before k = after k

-- A nil result supplies no record. Transfer only needs the fields in the
-- consumer contract to be stable from production to keyword binding.
theorem handoff {pack : X → Option (Row K V)} {has : V → T → Prop}
    {produces consumes : Schema K T}
    (contract : ∀ x row, pack x = some row → Fits has produces row)
    (covers : ∀ k t, consumes k = some t → produces k = some t)
    {inputs : List X} {before after : Row K V}
    (selected : before ∈ inputs.filterMap pack)
    (stable : Preserves consumes before after) :
    Fits has consumes after := by
  obtain ⟨x, _, made⟩ := List.mem_filterMap.mp selected
  intro k t needed
  rw [← stable k t needed]
  exact contract x before made k t (covers k t needed)

-- If a keyword breaks, identify a particular earlier producer or field change.
theorem leak {pack : X → Option (Row K V)} {has : V → T → Prop}
    {s : Schema K T} {inputs : List X} {before after : Row K V}
    (selected : before ∈ inputs.filterMap pack)
    (wrong : ¬ Fits has s after) :
    (∃ x ∈ inputs, pack x = some before ∧ ¬ Fits has s before) ∨
    ¬ Preserves s before after := by
  obtain ⟨x, used, made⟩ := List.mem_filterMap.mp selected
  by_cases ok : Fits has s before
  · right
    intro stable
    apply wrong
    intro k t needed
    rw [← stable k t needed]
    exact ok k t needed
  · exact Or.inl ⟨x, used, made, ok⟩

namespace Shop

def schema : Schema Bool Bool := some
def row : Row Bool Bool := some
def pack (take : Bool) := if take then some row else none

theorem witness :
    row ∈ [false, true].filterMap pack ∧
    Preserves schema row row ∧
    (∀ x r, pack x = some r → Fits Eq schema r) ∧
    Fits Eq schema row := by
  have ok : Fits Eq schema row := by
    intro k t h
    have same : k = t := Option.some.inj h
    exact ⟨k, rfl, same⟩
  refine ⟨by simp [pack], fun _ _ _ => rfl, ?_, ok⟩
  intro x r h
  cases x with
  | false => contradiction
  | true =>
    have same : row = r := Option.some.inj h
    exact same ▸ ok

theorem mutation : ¬ Fits Eq schema (fun _ => some false) := by
  intro h
  obtain ⟨v, eq, good⟩ := h true true rfl
  have bad : false = true := (Option.some.inj eq).trans good
  contradiction

end Shop

#print axioms handoff
#print axioms leak
#print axioms Shop.witness
#print axioms Shop.mutation

end TableClosure.Transfer
