import CoreRuby

namespace Sigfactory.RenderIvar
open CoreRuby

def read (s : State) (id : ObjId) (key : IvarName) :=
  (s.heap id).map (fun o => o.ivars key)

-- Protected references only. A referenced object may itself be mutable.
def Keeps (keys : List IvarName) (s t : State) : Prop :=
  ∀ id key, key ∈ keys → read t id key = read s id key

def excludes (names keys : List IvarName) : Bool :=
  names.all fun name => !(keys.contains name)

theorem write_keeps {names keys : List IvarName} {x : IvarName}
    (safe : excludes names keys = true) (member : x ∈ names)
    (s : State) (oid : ObjId) (v : Val) :
    Keeps keys s (s.writeIvar oid x v) := by
  have miss : x ∉ keys := by
    have h := List.all_eq_true.mp safe x member
    simpa using h
  intro id key watched
  have ne : key ≠ x := by rintro rfl; exact miss watched
  by_cases eq : id = oid
  · subst id
    cases h : s.heap oid <;> simp [read, State.writeIvar, h, ne]
  · simp [read, State.writeIvar, eq]

theorem dynamic_write {names keys : List IvarName} {x : IvarName}
    (safe : excludes names keys = true) (member : x ∈ names)
    {before ready : State} (args : Keeps keys before ready)
    (oid : ObjId) (v : Val) :
    Keeps keys before (ready.writeIvar oid x v) := by
  intro id key watched
  exact (write_keeps safe member ready oid v id key watched).trans (args id key watched)

#print axioms dynamic_write
end Sigfactory.RenderIvar
