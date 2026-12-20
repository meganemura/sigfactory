import Show

namespace Columns
open Constructor Fields Lifetime Branch ShowCall

-- Project one column from each table. Missing null: defaults to true.
inductive Kind where
  | string | integer
  deriving DecidableEq

structure Decl where
  kind : Kind
  nullArg : Option Bool

inductive Cell where
  | null | varchar (s : String) | integer (n : Int)
  deriving DecidableEq

def accepts (d : Decl) : Cell → Prop
  | .null => d.nullArg ≠ some false
  | .varchar _ => d.kind = .string
  | .integer _ => d.kind = .integer

-- The catalog stores the opposite polarity as attnotnull.
def compile (d : Decl) := (d.kind, !d.nullArg.getD true)

def conforms (pg : Kind × Bool) : Cell → Prop
  | .null => pg.2 = false
  | .varchar _ => pg.1 = .string
  | .integer _ => pg.1 = .integer

theorem schema (d : Decl) (v : Cell) : accepts d v ↔ conforms (compile d) v := by
  obtain ⟨k, _ | b⟩ := d
  · cases v <;> simp [accepts, conforms, compile]
  · cases b <;> cases v <;> simp [accepts, conforms, compile]

-- The outer option is successful decoding. Unknown SQL types fail closed.
def read : Cell → Option (Option String)
  | .null => some none
  | .varchar s => some (some s)
  | .integer _ => none

theorem reader {d : Decl} {v : Cell} (kind : d.kind = .string)
    (ok : conforms (compile d) v) : ∃ s, read v = some s := by
  have h := (schema d v).mpr ok
  cases v <;> simp_all [accepts, read]

structure Row where
  id : Nat
  value : Cell

-- Only true predicates survive WHERE. A missing row interrupts first!.
def select (rows : List Row) (key : Option Nat) :=
  (rows.filter (fun row => some row.id == key)).head?

theorem selected {rows : List Row} {key : Option Nat} {r : Row}
    (found : select rows key = some r) : r ∈ rows ∧ key = some r.id := by
  unfold select at found
  have h := List.mem_filter.mp (List.mem_of_mem_head? (by exact found))
  exact ⟨h.1, (eq_of_beq h.2).symm⟩

-- A session supplies either no user or the projected cell of a loaded user.
def login (u : Option Cell) : Option (Option String) :=
  match u with
  | none => some none
  | some v => read v

def controller (doc : Row) (u : Option Cell) (visible completed : Bool)
    (github path : Option String) : Rails :=
  ⟨some doc.id, fun _ => completed, u.map (fun _ => 0), fun _ => visible,
    fun _ => github, fun _ => path⟩

theorem database_to_branch {body : List Copy} {u p x y : Nat} {sites : List Access}
    (user : Stable body u x nullable nullable sites)
    (path : Stable body p y nullable nullable sites) (distinct : x ≠ y)
    (users docs : Decl) (uk : users.kind = .string) (dk : docs.kind = .string)
    (session : Option Cell) (visible completed : Bool) (ok : completed = true) (rows : List Row) (key : Option Nat)
    (usersOk : ∀ v, session = some v → conforms (compile users) v)
    (docsOk : ∀ r ∈ rows, conforms (compile docs) r.value)
    (doc : Row) (found : select rows key = some doc) :
    key = some doc.id ∧ ∃ github file s,
      login session = some github ∧ read doc.value = some file ∧
      assign body u p x y (controller doc session visible completed github file) = some (.string s) := by
  obtain ⟨mem, id⟩ := selected found
  obtain ⟨file, hf⟩ := reader dk (docsOk doc mem)
  have hu : ∃ g, login session = some g := by
    cases session with
    | none => exact ⟨none, rfl⟩
    | some v => exact reader uk (usersOk v rfl)
  obtain ⟨github, hg⟩ := hu
  obtain ⟨s, hs⟩ := (show_to_branch user path distinct
    (controller doc session visible completed github file) doc.id rfl ok).2.2
  exact ⟨id, github, file, s, hg, hf, hs⟩

#print axioms database_to_branch
end Columns
