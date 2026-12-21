import NilGuard
import Flow

namespace Truthiness
open Sigfactory

-- Object identities are natural numbers. Zero and the empty string
-- below represent Ruby values, distinct from the nil and false slots.
inductive Value where
  | nil | falseValue | trueValue | number (n : Int) | text (s : String)
  | record (model id : Nat) | other (id : Nat)
  deriving DecidableEq

def truth : Value → Bool
  | .nil | .falseValue => false
  | _ => true

theorem exactFalse (x : Value) :
    truth x = false ↔ x = .nil ∨ x = .falseValue := by
  cases x <;> simp [truth]

example : truth (.number 0) = true ∧ truth (.text "") = true := by decide

-- Only the previous snapshot's projected object slots may be reused.
structure Path where
  inverted : Bool
  taken : Bool
  slot : Nat
  writes : List Nat

def accepts (p : Path) :=
  (p.taken != p.inverted) && decide (p.slot ∉ p.writes)

theorem live (p : Path) (ok : accepts p = true)
    (env write : Nat → Nat) (heap : Nat → Value)
    (hit : xor p.inverted (truth (heap (env p.slot))) = p.taken) :
    let current := NilGuard.runWrites env write p.writes p.slot
    current = env p.slot ∧ heap current ≠ .nil ∧ heap current ≠ .falseValue := by
  simp only [accepts, Bool.and_eq_true, decide_eq_true_eq, bne_iff_ne] at ok
  have same := NilGuard.unchanged env write p.slot p.writes ok.2
  have pos : truth (heap (env p.slot)) ≠ false := by
    intro h
    rw [h, Bool.xor_false] at hit
    exact ok.1 hit.symm
  rw [ne_eq, exactFalse, not_or] at pos
  exact ⟨same, by rw [same]; exact pos⟩

-- find_by uses the non-bang branch of the existing query contract.
def decode (model : Nat) : Flow.Outcome Nat → Option Value
  | .missing => some .nil
  | .record id => some (.record model id)
  | .raised => none

theorem finder (model : Nat) (p : Path) (ok : accepts p = true)
    (env write : Nat → Nat) (heap : Nat → Value)
    (hit : xor p.inverted (truth (heap (env p.slot))) = p.taken)
    (rows : List Nat) (source : decode model (Flow.run false rows) = some (heap (env p.slot))) :
    ∃ id ∈ rows, heap (NilGuard.runWrites env write p.writes p.slot) = .record model id := by
  obtain ⟨same, ne, _⟩ := live p ok env write heap hit
  rw [same] at ne ⊢
  cases rows with
  | nil => simp [Flow.run, decode, Ne.symm ne] at source
  | cons id rest =>
    simp [Flow.run, decode] at source
    exact ⟨id, by simp, source.symm⟩

def orElse (x : Value) (fallback : Unit → Value) :=
  if truth x then x else fallback ()

theorem fallback (m : Nat) (rows : List Nat) (f : Unit → Value) (x : Value)
    (src : decode m (Flow.run false rows) = some x) :
    (truth x = false ↔ rows = []) ∧
    orElse x f = (if rows.isEmpty then f () else x) := by
  cases rows <;> simp [Flow.run, decode] at src <;> subst x <;> simp [truth, orElse]

example : accepts ⟨false, true, 0, [1, 0]⟩ = false := by decide
example : accepts ⟨false, false, 0, []⟩ = false := by decide
#print axioms finder
end Truthiness
