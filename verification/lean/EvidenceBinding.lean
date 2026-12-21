namespace Sigfactory.EvidenceBinding

-- Interned keys and exact evidence dependencies in a shared namespace.
abbrev Rows := List (Nat × Nat)
def bucket (rows : Rows) (key : Nat) :=
  (rows.filter (fun p => p.1 == key)).map Prod.snd

def reuse (before after : Rows) (key : Nat) : Bool :=
  match bucket before key, bucket after key with
  | [a], [b] => a == b
  | _, _ => false

theorem unique (rows : Rows) (key x a : Nat) (mem : (key,x) ∈ rows)
    (one : bucket rows key = [a]) : x = a := by
  have h : x ∈ bucket rows key :=
    List.mem_map.mpr ⟨(key,x), List.mem_filter.mpr ⟨mem, by simp⟩, rfl⟩
  simpa [one] using h

theorem transfer (before after : Rows) (key x y : Nat)
    (old : (key,x) ∈ before) (now : (key,y) ∈ after)
    (ok : reuse before after key = true) (P : Nat → Prop) (proved : P x) : P y := by
  unfold reuse at ok
  split at ok
  · rename_i a b ha hb
    rw [unique after key y b now hb, ← beq_iff_eq.mp ok, ← unique before key x a old ha]
    exact proved
  · contradiction

example : reuse [(1,2)] [(1,2),(1,2)] 1 = false := by decide
example : reuse [(1,2)] [(1,3)] 1 = false := by decide
#print axioms transfer
end Sigfactory.EvidenceBinding
