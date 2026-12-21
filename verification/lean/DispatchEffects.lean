import SelectorBound

namespace Sigfactory.DispatchEffects
open SelectorBound

-- An effect table covers one observation (e.g. definition writes
-- or changes to instance lookup). Missing rows fail closed.
structure Row where
  name : String
  hazard : Bool
  calls : List String

inductive Reaches (rows : List Row) : String → Prop where
  | missing (name) (absent : ∀ r ∈ rows, r.name ≠ name) : Reaches rows name
  | direct (r) (known : r ∈ rows) (bad : r.hazard = true) : Reaches rows r.name
  | via (r) (known : r ∈ rows) (n) (edge : n ∈ r.calls) (later : Reaches rows n) :
      Reaches rows r.name

-- A supplied invariant is a finite set of names closed under calls.
-- Check every alternative for each name, including recursive edges.
def closed (rows : List Row) (safe : List String) :=
  safe.all fun n =>
    rows.any (fun r => r.name == n) &&
      rows.all fun r => r.name != n || (!r.hazard && r.calls.all (safe.contains ·))

theorem excludes (rows safe) (ok : closed rows safe = true)
    (n : String) (bad : Reaches rows n) : n ∉ safe := by
  simp [closed] at ok
  induction bad with
  | missing name absent =>
    intro mem
    obtain ⟨r, known, eq⟩ := (ok name mem).1
    exact absent r known eq
  | direct r known bad =>
    intro mem
    have h := (ok _ mem).2 r known
    simp [bad] at h
  | via r known n edge later ih =>
    intro mem
    have h := (ok _ mem).2 r known
    simp at h
    exact ih (h.2 n edge)

-- Only a finite bound on at least one side can cover a path.
def covered (safe : List String) (p : Path) :=
  match p.entry, p.guard with
  | none, none => false
  | some xs, _ => xs.all fun n => !allows p.guard n || safe.contains n
  | none, some ys => ys.all (safe.contains ·)

def clear (pin : Nat) (paths : List Path) (rows : List Row) (safe : List String) :=
  !paths.isEmpty && closed rows safe && paths.all fun p =>
    SendLookup.classify pin p.lookup == .primitive && covered safe p

theorem inRegion (pin paths rows safe) (ok : clear pin paths rows safe = true)
    (p : Path) (seen : p ∈ paths) (n : String) (hit : possible pin p n) :
    n ∈ safe := by
  simp only [clear, Bool.and_eq_true_iff, List.all_eq_true, beq_iff_eq] at ok
  obtain ⟨prim, bound⟩ := ok.2 p seen
  obtain ⟨ys, fit, direct⟩ := hit
  obtain ⟨a,b⟩ := direct ((SendLookup.precise _ _).mp prim ys fit)
  cases p with
  | mk entry guard lookup =>
    cases entry <;> cases guard <;> simp [covered, allows] at bound a b
    all_goals first | exact bound n a | exact bound n b | exact (bound n a).resolve_left (by simpa using b)

theorem sound (pin paths rows safe) (ok : clear pin paths rows safe = true)
    (p : Path) (seen : p ∈ paths) (n : String) (hit : possible pin p n) :
    ¬ Reaches rows n := by
  have mem := inRegion pin paths rows safe ok p seen n hit
  simp only [clear, Bool.and_eq_true_iff] at ok
  exact fun bad => excludes rows safe ok.1.2 n bad mem

#print axioms sound
end Sigfactory.DispatchEffects
