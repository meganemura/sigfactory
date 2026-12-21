import TailFrame

namespace Sigfactory.TailCallee
open TailFrame

-- The callee sees the block only as an effectful function. In particular
-- it cannot inspect a Proc binding or stash the underlying Ruby Proc.
abbrev Result (S : Type) := S × Sum Nat Nat
abbrev Block (S : Type) := Nat → S → Result S

def program {S : Type} (prepare : Frame → Result S)
    (body : Frame → Block S) (invoke : Nat → S → Block S → Result S)
    (f : Frame) : Result S :=
  match prepare f with
  | (s, .inl e) => (s, .inl e)
  | (s, .inr receiver) => invoke receiver s (body f)

def supported {A : Type} (reads : List Nat) (part : Frame → A) :=
  ∀ f g, (∀ i ∈ reads, f i = g i) → part f = part g

theorem rewrite {S : Type} (prepare : Frame → Result S)
    (body : Frame → Block S) (invoke : Nat → S → Block S → Result S)
    (f : Frame) (key : Nat) (prefixReads bodyReads : List Nat)
    (fresh : key ∉ prefixReads ++ bodyReads)
    (prefixOk : supported prefixReads prepare)
    (bodyOk : ∀ arg s, supported bodyReads (fun env => body env arg s)) :
    wrapped (program prepare body invoke) f key = program prepare body invoke f := by
  apply safe _ _ _ _ fresh
  intro g same
  have p := prefixOk f g (fun i hi => same i (List.mem_append_left _ hi))
  have b : body f = body g := by
    funext arg s
    exact bodyOk arg s f g (fun i hi => same i (List.mem_append_right _ hi))
  unfold program
  rw [p, b]

#print axioms rewrite
end Sigfactory.TailCallee
