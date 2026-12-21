import Lean
import MapResults

namespace Sigfactory.RangeCertificate
open MapResults

-- IDs are local to this observation. Ruby extracts the exact UTC Time IDs.
structure Evidence where
  resultType : String
  times : List Nat
  yields : List Nat
  returned : List Nat
  hours : List Nat
  deriving Lean.FromJson

def check (e : Evidence) (expected : List Nat) : Bool :=
  e.resultType == "::Array[::Time]" &&
  e.hours == expected && e.times.length == expected.length &&
  e.yields == e.times && run (e.yields.map Exit.emit) == .array e.returned

theorem collect (xs : List Nat) : run (xs.map Exit.emit) = .array xs := by
  induction xs with
  | nil => rfl
  | cons _ _ ih => simp [run, ih]

theorem sound (e expected) (ok : check e expected = true) :
    e.resultType = "::Array[::Time]" ∧ e.hours = expected ∧
    e.returned = e.times ∧ e.returned.length = expected.length ∧
    ∀ x ∈ e.returned, x ∈ e.times := by
  simp only [check, Bool.and_eq_true, beq_iff_eq] at ok
  obtain ⟨⟨⟨⟨r,h⟩,len⟩,ys⟩,out⟩ := ok
  have same : e.returned = e.times := by
    rw [collect, ys] at out
    exact (Outcome.array.inj out).symm
  refine ⟨r,h,same,by rw [same, len],?_⟩
  have good := typed (fun x => x ∈ e.times) (e.yields.map Exit.emit) (by
    intro a ha
    obtain ⟨v,hv,rfl⟩ := List.mem_map.mp ha
    exact ys ▸ hv)
  rw [out] at good
  exact good
end Sigfactory.RangeCertificate

open Lean Sigfactory.RangeCertificate

def main (args : List String) : IO Unit := do
  let [path, n] := args | throw (IO.userError "expected certificate and count")
  let some count := n.toNat? | throw (IO.userError "invalid count")
  let raw ← IO.FS.readFile path
  let .ok e := Json.parse raw >>= (fromJson? (α := Evidence))
    | throw (IO.userError "invalid evidence")
  unless check e (List.range count) do throw (IO.userError "rejected")
  IO.println "observed range accepted"
