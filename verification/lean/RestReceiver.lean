import Positionals
import YieldSource

namespace Sigfactory.RestReceiver

-- Already normalized positional input, after Ruby keyword handling.
def capture (s : Shape) (args : List Nat) :=
  (args.drop (s.required + s.optional)).take (args.length - upper s)

theorem exactLength (s : Shape) (args : List Nat) :
    (capture s args).length = args.length - upper s := by
  simp only [capture, List.length_take, List.length_drop, upper, lower]
  omega

theorem atIndex (s : Shape) (args : List Nat) (i : Nat)
    (h : i < args.length - upper s) :
    (capture s args)[i]? = args[s.required + s.optional + i]? := by
  simp [capture, h, List.getElem?_drop]

theorem bound (s : Shape) (args : List Nat) (rest : s.rest = true)
    (arity : lower s ≤ args.length) :
    Accepts s args.length ∧
    args.length = s.required + min s.optional (args.length - lower s) +
      (capture s args).length + s.trailing := by
  refine ⟨(bounds _ _).mpr ⟨arity, Or.inl rest⟩, ?_⟩
  rw [exactLength]
  unfold upper lower at *
  omega

theorem reads (s : Shape) (args : List Nat) (snapshots : List (List Nat))
    (stable : ∀ xs ∈ snapshots, xs ⊆ capture s args) :
    ∀ x ∈ YieldSource.scan 0 snapshots, x ∈ args := by
  apply YieldSource.scan_safe
  intro xs mem x hx
  exact List.mem_of_mem_drop (List.mem_of_mem_take (stable xs mem hx))

#print axioms atIndex
#print axioms bound
#print axioms reads
end Sigfactory.RestReceiver
