import Lean
import Positionals
import MapResults

namespace Sigfactory.RangeOverloads
open MapResults

-- Required then optional positional slots. True means every Integer fits.
structure Alt where
  req : List Bool
  opt : List Bool
  result : String
  deriving Lean.FromJson

def shape (a : Alt) : Shape := ⟨a.req.length, a.opt.length, false, 0⟩

def fits (a : Alt) (n : Nat) :=
  decide (a.req.length ≤ n ∧ n ≤ a.req.length + a.opt.length)

theorem arity (a n) : fits a n = true ↔ Accepts (shape a) n := by
  rw [bounds]
  simp [fits, shape, lower, upper]

def check (alts : List Alt) (n : Nat) (target : String) :=
  alts.any (fun a => fits a n && ((a.req ++ a.opt).take n).all id) &&
  alts.all (fun a => !fits a n || a.result == target)

theorem coverage (alts n target) (ok : check alts n target = true) :
    (∃ a ∈ alts, Accepts (shape a) n ∧ ∀ b ∈ (a.req ++ a.opt).take n, b = true) ∧
    ∀ a ∈ alts, Accepts (shape a) n → a.result = target := by
  simp only [check, Bool.and_eq_true, List.any_eq_true, List.all_eq_true, arity, id_eq] at ok
  refine ⟨ok.1, ?_⟩
  intro a mem accepts
  simpa [(arity a n).mpr accepts] using ok.2 a mem

theorem mapped (alts n target) (ok : check alts n target = true)
    (hasType : String → Nat → Prop) (xs : List Exit)
    (evidence : ∀ e ∈ xs, match e with
      | .emit v => ∃ a ∈ alts, Accepts (shape a) n ∧ hasType a.result v
      | .stop _ => False
      | .raiseError _ => True) :
    valid (hasType target) (run xs) := by
  apply typed
  intro e mem
  have h := evidence e mem
  cases e with
  | emit v =>
    obtain ⟨a,ha,hn,hv⟩ := h
    rw [(coverage _ _ _ ok).2 a ha hn] at hv
    exact hv
  | _ => exact h

structure Input where
  alts : List Alt
  count : Nat
  target : String
  deriving Lean.FromJson
end Sigfactory.RangeOverloads

open Lean Sigfactory.RangeOverloads
def main (args : List String) : IO Unit := do
  let [file] := args | throw (IO.userError "expected input")
  let raw ← IO.FS.readFile file
  let .ok row := Json.parse raw >>= (fromJson? (α := Input))
    | throw (IO.userError "invalid data")
  unless check row.alts row.count row.target do throw (IO.userError "rejected overloads")
  IO.println "integer domain covered and results agree"
