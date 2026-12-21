import SharedHandlers
import Super
namespace Sigfactory.HandlerPath
open Lookup SuperLookup SharedHandlers

-- Retain the suffix after an unknown cell, which might call super.
def spine (calls : Nat → Bool) : List Cell → List Cell
  | [] | .inl .blocked :: _ => []
  | .inl .miss :: xs => spine calls xs
  | .inl (.body id) :: xs =>
    .inl (.body id) :: (if calls id then spine calls xs else [])
  | .inr key :: xs => .inr key :: spine calls xs

-- Keep executed prefixes even when a later lookup fails.
def trace (calls : Nat → Bool) : List Slot → List Nat
  | [] | .blocked :: _ => []
  | .miss :: xs => trace calls xs
  | .body id :: xs => id :: (if calls id then trace calls xs else [])

def observe (calls : Nat → Bool) (env : Env) (xs : List Cell) :=
  let chain := xs.map (read env)
  (trace calls chain, path calls chain)

theorem normalize (calls env xs) :
    observe calls env (spine calls xs) = observe calls env xs := by
  induction xs with
  | nil => rfl
  | cons c xs ih =>
    simp only [observe, Prod.mk.injEq] at ih
    cases c with
    | inl s =>
      cases s with
      | body id =>
        cases h : calls id <;> simp [observe, spine, SharedHandlers.read, trace, path, h, ih.1, ih.2]
      | _ => simp [observe, spine, SharedHandlers.read, trace, path, ih.1, ih.2]
    | inr k =>
      cases h : env k <;> simp [observe, spine, SharedHandlers.read, trace, path, h, ih.1, ih.2]

theorem preserved (calls xs ys) (ok : spine calls xs = spine calls ys) (env : Env) :
    observe calls env xs = observe calls env ys := by
  rw [← normalize calls env xs, ← normalize calls env ys, ok]

-- Two failed paths can already have entered distinct handlers.
example : path (fun _ => true) [.body 1] = path (fun _ => true) [.body 2] := rfl
example : trace (fun _ => true) [.body 1] ≠ trace (fun _ => true) [.body 2] := by decide
#print axioms preserved
end Sigfactory.HandlerPath
