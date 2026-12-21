namespace AssociationTarget

structure Edge where
  owner : Nat
  target : Nat
  restrictDelete : Bool

def canDelete (e : Edge) (occupied : Bool) := !(e.restrictDelete && occupied)

def follow (e : Edge) (model : Nat) :=
  if model = e.owner then some e.target else none

theorem restriction (e : Edge) (m : Nat) :
    follow { e with restrictDelete := true } m = follow e m := by rfl

example : canDelete ⟨0,1,false⟩ true ≠ canDelete ⟨0,1,true⟩ true := by decide

def path (join source child : Edge) (root : Nat) :=
  ((follow join root).bind (follow source)).bind (follow child)

theorem conditional (join source child : Edge) (root expected : Nat)
    (accepted : path join source child root = some expected)
    (middle found created : Nat)
    (collection : follow join root = some middle)
    (successfulFind : follow source middle = some found)
    (standardNew : follow child found = some created) :
    created = expected := by
  simp [path, collection, successfulFind, standardNew] at accepted
  exact accepted

#print axioms conditional
end AssociationTarget
