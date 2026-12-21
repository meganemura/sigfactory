import SuperArray
namespace Sigfactory.SuperOrWrite
open ControllerRenders

-- None as an input field means undefined. None as RHS means it raised.
inductive Event where
  | rhs | frozen | parent
  deriving DecidableEq

abbrev Result := List Event × Option Value × Option (List Value)

def sendPacket (first field arg : Value) :=
  SuperArray.payload .nil_ [] [first,field] arg

def run (old : Option Value) (rhs : Option Value) (frozen : Bool)
    (first arg : Value) : Result :=
  if truthy (old.getD .nil_) then
    ([.parent], old, some (sendPacket first (old.getD .nil_) arg))
  else match rhs with
    | none => ([.rhs], old, none)
    | some v =>
      if frozen then ([.rhs,.frozen], old, none)
      else ([.rhs,.parent], some v, some (sendPacket first v arg))

theorem reaches (old rhs frozen first arg) :
    (run old rhs frozen first arg).2.2.isSome = true ↔
      truthy (old.getD .nil_) = true ∨ rhs.isSome = true ∧ frozen = false := by
  cases rhs <;> cases frozen <;> cases h : truthy (old.getD .nil_) <;> simp [run, h]

theorem packetDef (a b c) : sendPacket a b c = [a,b,c] := rfl

theorem packet (old rhs frozen first arg xs)
    (sent : (run old rhs frozen first arg).2.2 = some xs) :
    xs = [first, (run old rhs frozen first arg).2.1.getD .nil_, arg] := by
  cases rhs <;> cases frozen <;> cases h : truthy (old.getD .nil_) <;>
    simp [run, h, packetDef] at sent ⊢ <;> exact sent.symm

theorem edit (old frozen first arg a b) :
    run old (some a) frozen first arg = run old (some b) frozen first arg ↔
      truthy (old.getD .nil_) = true ∨ frozen = true ∨ a = b := by
  cases frozen <;> cases h : truthy (old.getD .nil_) <;>
    simp [run, h, packetDef] <;> grind

-- With a falsy field and a successful RHS, freezing during evaluation
-- changes parent reachability even if entry was mutable.
theorem freezeDuring (old : Option Value) (v first arg) (h : truthy (old.getD .nil_) = false) :
    (run old (some v) false first arg).2.2.isSome = true ∧
    run old (some v) true first arg = ([.rhs,.frozen],old,none) := by
  simp [run, h]

#print axioms freezeDuring
#print axioms reaches
#print axioms packet
#print axioms edit
end Sigfactory.SuperOrWrite
