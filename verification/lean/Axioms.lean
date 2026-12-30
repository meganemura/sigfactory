import Lean

/-!
Reads compiled Lean files and says which declarations stand on more than
Lean's three usual axioms. `lean` ends well for a proof with `sorry`, for an
`axiom` of the file's own, and for `native_decide`, which trusts the compiler,
so the exit status alone does not show that a theorem is proved.

  lean --run Axioms.lean FILE.olean ...

It reads each file by itself and loads none of its imports, since two models
may give two things one name. So a declaration is asked for what it names
itself: a theorem of another file is that file's to answer for, and
`check.sh` hands over every one.

An `example` leaves nothing in a compiled file, so none is read here.
`check.sh` makes Lean's warning about `sorry` an error, which finds one there
unless the file turns the warning off, and `native_decide` in one passes.
-/

open Lean

instance : MonadEnv (ReaderT Environment Id) where
  getEnv := read
  modifyEnv _ := pure ()

/-- The axioms that Lean's own library uses for ordinary proofs. -/
def usual : List Name := [``propext, ``Quot.sound, ``Classical.choice]

/-- The axioms below a name of Lean's library that are not usual. Another
name is a declaration of some file, which answers for itself. -/
def unusual (library : Environment) (name : Name) : Array Name :=
  if library.contains name then
    ((collectAxioms name : ReaderT Environment Id (Array Name)).run library).filter (!usual.contains ·)
  else #[]

/-- What of one compiled file stands on another axiom. The answers about
Lean's library are kept in `asked`, since the files ask for the same names. -/
def report (library : Environment) (asked : IO.Ref (Std.HashMap Name (Array Name))) (path : System.FilePath) :
    IO (Array String) := do
  let (data, _) ← readModuleData path
  -- Lean keeps the proofs of a `module` in another file, so here they would
  -- look like nothing to answer for.
  if data.isModule then
    return #[s!"{path}: is a `module`, whose proofs this does not read"]
  let mut found := #[]
  for constant in data.constants do
    if let .axiomInfo _ := constant then
      found := found.push s!"{path}: {constant.name} is an axiom of the file's own"
    let mut stands : Array Name := #[]
    for used in constant.getUsedConstantsAsSet do
      let known := (← asked.get)[used]?
      let answer := known.getD (unusual library used)
      if known.isNone then asked.modify (·.insert used answer)
      for one in answer do
        unless stands.contains one do stands := stands.push one
    unless stands.isEmpty do
      found := found.push s!"{path}: {constant.name} stands on {stands.toList}"
  return found

def main (paths : List String) : IO UInt32 := do
  if paths.isEmpty then
    IO.eprintln "usage: lean --run Axioms.lean FILE.olean ..."
    return 1
  initSearchPath (← findSysroot)
  let library ← importModules #[{ module := `Init }, { module := `Std }, { module := `Lean }] {}
  let asked ← IO.mkRef {}
  let mut found := #[]
  for path in paths do found := found ++ (← report library asked path)
  for line in found do IO.eprintln line
  return if found.isEmpty then 0 else 1
