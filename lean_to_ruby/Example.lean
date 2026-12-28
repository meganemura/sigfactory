namespace Shop

def remaining (stock sold : Nat) : Nat := stock - sold
def perBox (stock boxes : Nat) : Nat := stock / boxes
def label (available : Bool) : String := if available then "available" else "sold out"

def Not (n : Nat) : Nat := n - 1
def left (n : Nat) : Nat := Not n

structure Array where
  Initialize : Nat
def basket : List Nat := []
def count (a : Array) : Nat := a.Initialize

def save (f : Nat → Nat → Nat) (n : Nat) : Option (Nat → Nat) := some (f n)
def first {α β : Type} (_a : α) (b : β) : Option (Nat → β) := some (fun _ => b)
def keep {β : Type} (f : Nat → β) (n : Nat) : Option β := some (f n)
def saved (f : Nat → Nat → Nat) (n : Nat) : Option (Nat → Nat) := keep f n
def pack {β : Type} (b : β) : Option (Nat → β) := some (fun _ => b)
def packed (f : Nat → Nat) : Option (Nat → Nat → Nat) := pack f
end Shop

def main : IO Unit := do
  for stock in [0, 1, 7, 100000000000000000000] do
    for amount in [0, 1, 3, 8] do
      IO.println s!"{stock} {amount} {Shop.remaining stock amount} {Shop.perBox stock amount}"
  IO.println (Shop.label false)
  IO.println (Shop.label true)
  IO.println (Shop.left 7)
  IO.println Shop.basket
  IO.println (Shop.count ⟨7⟩)
