import Fields

namespace Lifetime
open Constructor Fields

-- Events on the tracked receiver. Calls have their effects expanded
-- into the trace under the closed-world premise of the extractor.
inductive Access where
  | read (field : Nat)
  | write (field : Nat)
  deriving DecidableEq

-- A write may install any object. Reads do not change the store.
def replay : List (Access × Nat) → Env → Env
  | [], s => s
  | (.read _, _) :: tail, s => replay tail s
  | (.write dst, v) :: tail, s =>
    replay tail (fun k => if k = dst then v else s k)

def Covered (sites : List Access) (trace : List (Access × Nat)) :=
  ∀ e ∈ trace, e.1 ∈ sites

theorem frame {sites : List Access} {field : Nat}
    (clean : Access.write field ∉ sites)
    (trace : List (Access × Nat)) (covered : Covered sites trace) (state : Env) :
    replay trace state field = state field := by
  induction trace generalizing state with
  | nil => rfl
  | cons e tail ih =>
    have rest : Covered sites tail := fun a h => covered a (List.mem_cons_of_mem _ h)
    obtain ⟨access, value⟩ := e
    cases access with
    | read => exact ih rest state
    | write dst =>
      have ne : field ≠ dst := by
        intro h
        subst dst
        exact clean (covered _ List.mem_cons_self)
      rw [replay, ih rest]
      simp [ne]

def Stable (body : List Copy) (field src : Nat) (input output : Ty)
    (sites : List Access) : Prop :=
  ∀ classify args state trace, tag classify (args src) ∈ input.tags →
    Covered sites trace →
    let final := replay trace (run args body state)
    final field = args src ∧ tag classify (final field) ∈ output.tags

theorem stable {body : List Copy} {field src : Nat} {input output : Ty}
    {sites : List Access} (initial : Stored body field src input output)
    (clean : Access.write field ∉ sites) :
    Stable body field src input output sites := by
  intro classify args state trace h covered
  dsimp only
  rw [frame clean trace covered]
  exact initial classify args state h

#print axioms stable
end Lifetime
