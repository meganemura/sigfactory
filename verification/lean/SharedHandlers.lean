import PublicForward
namespace Sigfactory.SharedHandlers
open Lookup PublicForward

-- Equal keys require independent evidence of equal slots across versions.
abbrev Cell := Sum Slot Nat
abbrev Env := Nat → Slot

def read (env : Env) : Cell → Slot
  | .inl s => s
  | .inr key => env key

-- Erase misses and truncate at the first certain blocker or winner.
def trim : List Cell → List Cell
  | [] | .inl .blocked :: _ => []
  | .inl .miss :: xs => trim xs
  | .inl (.body id) :: _ => [.inl (.body id)]
  | .inr k :: xs => .inr k :: trim xs

theorem normalize (env : Env) (xs : List Cell) :
    resolve ((trim xs).map (read env)) = resolve (xs.map (read env)) := by
  induction xs with
  | nil => rfl
  | cons c xs ih =>
    cases c with
    | inl s => cases s <;> simp [trim, read, resolve, ih]
    | inr k => cases h : env k <;> simp [trim, read, resolve, h, ih]

def same (a b : List Entry) (xs ys : List Cell) : Bool :=
  match direct a, direct b with
  | some i, some j => i == j
  | none, none => decide (trim xs = trim ys)
  | _, _ => false

theorem preserved (a b xs ys) (ok : same a b xs ys = true) (env : Env) :
    route a (xs.map (read env)) = route b (ys.map (read env)) := by
  unfold same at ok
  unfold route
  cases ha : direct a <;> cases hb : direct b <;> simp [ha, hb] at ok ⊢
  · rw [← normalize env xs, ← normalize env ys, ok]
  · exact ok

example : same [] [] [.inr 1] [.inl .miss, .inr 1] = true := rfl
example : same [] [] [.inr 1] [.inr 2] = false := rfl
example : same [] [] [.inr 1] [.inr 1, .inl (.body 2)] = false := rfl
#print axioms preserved
end Sigfactory.SharedHandlers
