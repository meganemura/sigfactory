import FormatOutput
namespace Sigfactory.FormatNegotiation
open FormatSelection

-- Parsed request priorities. 0 is ALL. Registration order retains
-- the same head after first-wins deduplication.
def choose (arms : List Arm) : List Nat → Option Nat
  | [] => none
  | k :: ks =>
    if k == 0 then arms.head?.map Prod.fst
    else if (first k arms).isSome then some k else choose arms ks

def negotiate (arms : List Arm) (requested : List Nat) :=
  (choose arms requested).or
    (if (first 0 arms).isSome then requested.head? else none)

-- Nonempty request, no mismatch or exceptional setup. none denotes
-- failed negotiation, some 0 is a successful nil in the tag fixture.
def outcome (arms : List Arm) (requested : List Nat) :=
  (negotiate arms requested).bind (select arms)

theorem normal (arms : List Arm) (requested tags : List Nat) (t : Nat)
    (ok : FormatOutput.accepts arms tags = true)
    (done : outcome arms requested = some t) : t ∈ tags := by
  unfold outcome at done
  cases h : negotiate arms requested <;> rw [h] at done
  case none => contradiction
  case some k => exact FormatOutput.normal arms tags k t ok done

example : outcome [(0,0),(2,1)] [3,2] = some 1 := rfl
example : outcome [(1,0),(1,1)] [0] = some 0 := rfl
example : outcome [(1,0)] [2] = none := rfl
#print axioms normal
end Sigfactory.FormatNegotiation
