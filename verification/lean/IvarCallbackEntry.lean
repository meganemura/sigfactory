import IvarReadGuard
namespace Sigfactory.IvarCallbackEntry
open IvarReadGuard IvarCopy

-- Only the continuation of a normally returning, selected before callback.
structure Outcome where
  returned : Bool
  performed : Bool

def continues (o : Outcome) := o.performed = false

-- Interpret response effects separately from the callback's Ruby value.
def gate (present : Bool) (missing : Outcome) : Outcome :=
  if present then ⟨true, false⟩ else missing

theorem entry (x : Tag) (missing : Outcome) (halts : missing.performed = true)
    (entered : continues (gate (decide (x ≠ .missing)) missing)) :
    x ≠ .missing := by
  intro eq
  simp [continues, gate, eq, halts] at entered

-- The successful arm preserves the tested slot. Include every intervening
-- effect up to the read, including around callbacks and action prefixes.
theorem read (x y : Tag) (missing : Outcome) (halts : missing.performed = true)
    (entered : continues (gate (decide (x ≠ .missing)) missing))
    (suffix : List Step) (run : Runs suffix x y)
    (cert : suffix.foldl (fun b e => transfer e b) true = true) :
    y ≠ .missing :=
  safe run true (fun _ => entry x missing halts entered) cert

example : continues (gate false ⟨false, false⟩) := rfl
example : ¬ continues (gate false ⟨true, true⟩) := by simp [continues, gate]
#print axioms read
end Sigfactory.IvarCallbackEntry
