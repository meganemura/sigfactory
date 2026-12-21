import SelectorBound

namespace Sigfactory.SelectorBinding
open SelectorBound SendLookup PrimitiveSend NewBinding Lookup PartialLookup

structure Edge where
  path : Path
  form : Form

-- Correlate selector and argument count on the same edge. Missing
-- or unsupported argument evidence contributes no arity restriction.
def viable (pin : Nat) (name : String) (s : Shape) (k : Keywords) (e : Edge) :=
  keepName pin e.path name &&
    PrimitiveSend.keep [classify pin e.path.lookup] e.form s k

def retain (pin : Nat) (edges : List Edge) (name : String) (s : Shape) (k : Keywords) :=
  edges.isEmpty || edges.any (viable pin name s k)

theorem sound (pin : Nat) (edges : List Edge) (name : String) (s : Shape) (k : Keywords)
    (e : Edge) (seen : e ∈ edges) (ys : List Slot) (fits : Fits e.path.lookup ys)
    (args : List Nat) (keys : List String)
    (direct : resolve ys = some pin →
      allows e.path.entry name = true ∧ allows e.path.guard name = true ∧
      delivers .primitive e.form args keys)
    (entered : Binds s k args.length keys) :
    retain pin edges name s k = true := by
  have bound : possible pin e.path name :=
    ⟨ys, fits, fun h => ⟨(direct h).1, (direct h).2.1⟩⟩
  have shape := SendLookup.retained pin [e.path.lookup] e.path.lookup ys (by simp)
    fits e.form s k args keys (fun h => (direct h).2.2) entered
  apply Bool.or_eq_true_iff.mpr
  exact .inr (List.any_eq_true.mpr ⟨e, seen, Bool.and_eq_true_iff.mpr
    ⟨(SelectorBound.exact _ _ _).mpr bound, shape⟩⟩)

-- Unknown selector, but a known one-argument tail and a pinned primitive.
theorem one (pin : Nat) (xs : Snapshot) (stable : classify pin xs = .primitive)
    (name : String) (s : Shape) (k : Keywords) (id arg : Nat) :
    retain pin [⟨⟨none, none, xs⟩, .direct id [arg]⟩] name s k = true ↔
      Binds s k 1 [] := by
  simp [retain, viable, keepName, allows, PrimitiveSend.keep, count, stable, exact_shape]

theorem invalidated (pin : Nat) (edges : List Edge) (name : String) (s : Shape)
    (k : Keywords) (e : Edge) (seen : e ∈ edges)
    (stale : classify pin e.path.lookup = .unknown) :
    retain pin edges name s k = true := by
  apply Bool.or_eq_true_iff.mpr
  apply Or.inr
  apply List.any_eq_true.mpr
  refine ⟨e, seen, ?_⟩
  cases h : e.form <;>
    simp [viable, h, keepName, PrimitiveSend.keep, count, stale]

#print axioms sound
#print axioms one
#print axioms invalidated
end Sigfactory.SelectorBinding
