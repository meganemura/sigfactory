import RecordDemand
import ReceiverTransfer

namespace Sigfactory.RecordRead
open RecordMerge

-- Token 0 denotes nil. [] has the ordinary nil default.
inductive Source where
  | omit
  | literal (v : Nat)
  | lookup (key : Nat)
  | fetch (key : Nat) (fallback : Source)

def patch (h : Nat → Cell) : Source → Cell
  | .omit => none
  | .literal v => some v
  | .lookup k => some ((h k).getD 0)
  | .fetch k rest => (h k).or (patch h rest)

-- For fetch with a lazy block the miss path must produce a value.
def valid : Source → Prop
  | .omit => False
  | .fetch _ rest => valid rest
  | _ => True

theorem present (h s) (ok : valid s) : (patch h s).isSome = true := by
  induction s with
  | «omit» => cases ok
  | fetch k rest ih => cases e : h k <;> simp [patch, e, ih ok]
  | _ => rfl

def reads (a b : Nat → Cell) : Source → Prop
  | .omit => True
  | .literal _ => True
  | .lookup k => (a k).getD 0 = (b k).getD 0
  | .fetch k rest => a k = b k ∧ (a k = none → reads a b rest)

theorem replay (a b s) (same : reads a b s) : patch a s = patch b s := by
  induction s with
  | lookup k => exact congrArg some same
  | fetch k rest ih =>
    obtain ⟨eq, miss⟩ := same
    simp only [patch, ← eq]
    cases e : a k with
    | none => exact ih (miss e)
    | some _ => rfl
  | _ => rfl

theorem reuse (a b : Nat → Cell) (k s) (same : reads a b s)
    (base : valid s ∨ a k = b k) :
    choose (a k) (patch a s) = choose (b k) (patch b s) := by
  rw [← replay a b s same, RecordDemand.reuse]
  exact base.imp_left (present a s)

-- Applicability is a separate receiver fact, preserved along both edges.
theorem propagate {K : Type} (applies : K → Prop) (first second : K → K → Prop)
    (left : ReceiverTransfer.Safe applies first)
    (right : ReceiverTransfer.Safe applies second)
    (env : K → Nat → Cell) (observe : K → Cell) (k s)
    (contract : ∀ x, applies x → observe x = choose (env x k) (patch (env x) s))
    (x y : K) (start : applies x) (path : ReceiverTransfer.chain first second x y)
    (same : reads (env x) (env y) s) (base : valid s ∨ env x k = env y k) :
    applies y ∧ observe x = observe y := by
  have stop := ReceiverTransfer.compose left right x y start path
  refine ⟨stop, ?_⟩
  rw [contract x start, contract y stop]
  exact reuse _ _ _ _ same base

#print axioms reuse
#print axioms propagate
end Sigfactory.RecordRead
