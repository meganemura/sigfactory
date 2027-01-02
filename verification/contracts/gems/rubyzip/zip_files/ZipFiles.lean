/- What `Zip::File.open` gives, for every application.

   The method makes a new archive, which may raise. With no block it
   returns that archive (`plain_is_an_archive`); with a block it returns
   what the block gives for the archive (`block_gives_its_value`). Ruby
   decodes what the conformance saw. -/
namespace Sigfactory.ZipFiles

/-- What a call ends with: an archive, the value a block gave, anything
    else, or an error. -/
inductive End where
  | archive | given | other | raised
  deriving DecidableEq

/-- `open`, for an archive that could be made or not, and a block or none. -/
def openWith {α : Type} (made : Option α) (block : Option (α → α)) : Option α :=
  match made, block with
  | none, _ => none
  | some file, none => some file
  | some file, some body => some (body file)

theorem plain_is_an_archive (made : Option End) :
    openWith made none = made := by
  cases made <;> rfl

theorem block_gives_its_value {α : Type} (file : α) (body : α → α) :
    openWith (some file) (some body) = some (body file) := rfl

def ending (result : Option End) : End := result.getD .raised

/-- What each call of the conformance ends with. -/
def expected (call : String) : End :=
  if call = "made" ∨ call = "read" then ending (openWith (some .archive) none)
  else if call = "missing" ∨ call = "damaged" then ending (openWith none none)
  else if call = "block" then ending (openWith (some .archive) (some fun _ => .given))
  else if call = "block_takes" then ending (openWith (some .archive) (some id))
  else .other

def agrees (rows : List (String × End)) : Bool :=
  !rows.isEmpty && rows.all fun row => row.2 = expected row.1

theorem agrees_sound (rows : List (String × End)) (h : agrees rows = true) : ∀ row ∈ rows, row.2 = expected row.1 := by
  simp only [agrees, Bool.and_eq_true, List.all_eq_true, decide_eq_true_eq] at h
  exact h.2

end Sigfactory.ZipFiles
