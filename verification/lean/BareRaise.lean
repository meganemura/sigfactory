import EnsureContext
namespace Sigfactory.BareRaise

variable {E S A : Type}

def bare (fallback : E) (outer : Option E) (p : Sum E A) : E :=
  (EnsureContext.current outer p).getD fallback

-- The prefix includes guard evaluation. A false decision selects a normal exit.
def handle (fallback caught : E) (outer : Option E) (prefixResult : S × Sum E Bool)
    (normal : A) : S × Sum E A :=
  (prefixResult.1, match prefixResult.2 with
    | .inl e => .inl e
    | .inr true => .inl (bare fallback outer (.inl caught : Sum E A))
    | .inr false => .inr normal)

theorem transparent (fallback caught : E) (outer : Option E) (before : S)
    (out : S × Sum E Bool) (normal : A) :
    handle fallback caught outer out normal = (before, .inl caught) ↔
      out.1 = before ∧ (out.2 = .inr true ∨ out.2 = .inl caught) := by
  rcases out with ⟨s, e | b⟩
  · simp [handle]
  · cases b <;> simp [handle, bare, EnsureContext.current]

theorem ambient (fallback : E) (a b : Option E) (p : Sum E A) :
    bare fallback a p ≠ bare fallback b p ↔
      (∃ x, p = .inr x) ∧ a.getD fallback ≠ b.getD fallback := by
  cases p <;> simp [bare, EnsureContext.current]

#print axioms transparent
#print axioms ambient
end Sigfactory.BareRaise
