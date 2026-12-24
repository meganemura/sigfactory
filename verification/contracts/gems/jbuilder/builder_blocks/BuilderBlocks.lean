/- What Jbuilder hands the block of a call, for every value.

   A key with no value merges a block that gets the builder. A key with a
   value, `array!`, and a call of the builder map the value: nil gives the
   block nothing, a list each element, and a Hash each pair. -/
namespace Sigfactory.BuilderBlocks

inductive Given where
  | builder | element | pair | other
  deriving DecidableEq

/-- What a call passes: nil, a list of some length, or a Hash of some size. -/
inductive Value where
  | nil | list (length : Nat) | pairs (size : Nat)

/-- `array!` with a block, through `_map_collection`. -/
def array : Value → List Given
  | .nil => []
  | .list length => List.replicate length .element
  | .pairs size => List.replicate size .pair

/-- `set!` with a block: `none` is the blank that stands for no value. -/
def set : Option Value → List Given
  | none => [.builder]
  | some value => array value

theorem no_value_gets_the_builder : ∀ given ∈ set none, given = .builder := by
  simp [set]

theorem a_list_gives_its_elements (length : Nat) :
    ∀ given ∈ set (some (.list length)), given = .element := by
  intro given held
  exact (List.mem_replicate.mp held).2

theorem a_hash_gives_its_pairs (size : Nat) :
    ∀ given ∈ set (some (.pairs size)), given = .pair := by
  intro given held
  exact (List.mem_replicate.mp held).2

theorem nil_gives_nothing : set (some .nil) = [] := rfl

def agrees (rows : List (List Given × List Given)) : Bool :=
  rows.all fun row => row.1 == row.2

theorem agrees_sound (rows : List (List Given × List Given)) (h : agrees rows = true) :
    ∀ row ∈ rows, row.1 = row.2 := by
  simpa [agrees] using h

end Sigfactory.BuilderBlocks
