import CallbackSnapshot

namespace CallbackBody
open CallbackRoot

abbrev Write := Nat × Bool
abbrev Store := Nat → Bool

def execute : List Write → Store → Store
  | [], s => s
  | (key, val) :: rest, s =>
    execute rest (fun i => if i = key then val else s i)

def lastWrite (field : Nat) : List Write → Option Bool
  | [] => none
  | (key, val) :: rest =>
    (lastWrite field rest).orElse fun _ => if key = field then some val else none

def summary (field : Nat) (writes : List Write) : Step :=
  match lastWrite field writes with
  | none => .keep
  | some true => .set
  | some false => .clear

theorem exactValue (field : Nat) (writes : List Write) (s : Store) :
    execute writes s field = (lastWrite field writes).getD (s field) := by
  induction writes generalizing s with
  | nil => rfl
  | cons w rest ih =>
    obtain ⟨k, v⟩ := w
    rw [execute, ih, lastWrite]
    cases lastWrite field rest <;> by_cases h : k = field <;> simp [h, Ne.symm, eq_comm, Option.orElse]

theorem exactStep (field : Nat) (writes : List Write) (s : Store) :
    outcomes (summary field writes) (s field) = [execute writes s field] := by
  rw [exactValue]
  unfold summary
  cases lastWrite field writes with
  | none => rfl
  | some v => cases v <;> rfl

theorem sequence (field : Nat) (bodies : List (List Write)) (s : Store) :
    run (bodies.map (summary field)) (s field) =
      [(bodies.foldl (fun state writes => execute writes state) s) field] := by
  induction bodies generalizing s with
  | nil => rfl
  | cons b bs ih =>
    simp only [List.map_cons, run, exactStep, List.flatMap_cons, List.flatMap_nil,
      List.append_nil, List.foldl_cons]
    exact ih (execute b s)

#print axioms sequence
#print axioms exactStep
end CallbackBody
