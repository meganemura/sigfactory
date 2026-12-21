import EachWrapper
namespace Sigfactory.NonemptyProducer
open EachWrapper RaiseBoundary ControllerRenders

variable {K : Type}

def produce (xs : List K) := if xs.isEmpty then none else some xs

theorem nonempty (xs ys : List K) (h : produce xs = some ys) : ys ≠ [] := by
  cases xs <;> simp [produce] at h
  rw [← h]
  simp

-- A separate snapshot admits intervening writes through aliases.
theorem reuse (eq : K → K → Bool) (attempt : K → Option Value)
    (xs ys now : List K) (h : produce xs = some ys)
    (last : now.getLast? = ys.getLast?)
    (refl : ∀ k, ys.getLast? = some k → attempt k = none → eq k k = true)
    (a b : Exit) :
    wrap a (loop (trace eq attempt now)) = wrap b (loop (trace eq attempt now)) := by
  have hn := nonempty xs ys h
  have present : now ≠ [] := by
    intro empty
    subst now
    simp at last
    exact hn (List.getLast?_eq_none_iff.mp last.symm)
  have hr : ∀ k, now.getLast? = some k → attempt k = none → eq k k = true := by
    rw [last]
    exact refl
  exact Classical.byContradiction fun diff => present ((edit eq attempt now hr a b).mp diff).1

#print axioms nonempty
#print axioms reuse
end Sigfactory.NonemptyProducer
