import RestReceiver

namespace JobReceiver

structure Record where
  model : Nat
  key : Nat
  content : Option String

abbrev Ref := Nat × Nat

def serialize (r : Record) : Ref := (r.model, r.key)

def restore (lookup : Ref → Option Record) (ref : Ref) :=
  (lookup ref).filter fun r => serialize r == ref

theorem delivered (sent received : Record) (lookup : Ref → Option Record)
    (ok : restore lookup (serialize sent) = some received) :
    received.model = sent.model ∧ received.key = sent.key := by
  simp [restore] at ok
  simpa [serialize] using ok.2

theorem propagated (sent received : Record) (lookup : Ref → Option Record)
    (ok : restore lookup (serialize sent) = some received)
    (inner outer other : List Record) :
    ∃ x, RestReceiver.receiver (inner ++ received :: outer) inner.length other = some x ∧
      serialize x = serialize sent := by
  apply RestReceiver.propagate [received] 0 received rfl inner outer other
  intro x hx
  simp at hx
  subst x
  simpa [serialize] using delivered sent received lookup ok

example : let a : Record := ⟨0, 1, none⟩
          let b : Record := ⟨0, 1, some "changed"⟩
          restore (fun _ => some b) (serialize a) = some b ∧ a.content ≠ b.content := by
  simp [restore, serialize]
#print axioms propagated
end JobReceiver
