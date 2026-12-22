import IvarCopy
namespace Sigfactory.IvarReadGuard
open IvarCopy

-- Facts refer to one receiver and slot. Unknown effects may change either.
inductive Step where
  | present
  | write (v : Tag)
  | preserve
  | unknown

def executes : Step → Tag → Tag → Prop
  | .present, x, y => x ≠ .missing ∧ y = x
  | .write v, _, y => y = v
  | .preserve, x, y => y = x
  | .unknown, _, _ => True

def transfer : Step → Bool → Bool
  | .present, _ => true
  | .write v, _ => decide (v ≠ .missing)
  | .preserve, b => b
  | .unknown, _ => false

inductive Runs : List Step → Tag → Tag → Prop
  | nil (x) : Runs [] x x
  | cons {e es x y z} : executes e x y → Runs es y z → Runs (e :: es) x z

theorem safe {es x z} (h : Runs es x z) (b : Bool)
    (init : b = true → x ≠ .missing)
    (cert : es.foldl (fun acc e => transfer e acc) b = true) : z ≠ .missing := by
  induction h generalizing b with
  | nil => exact init cert
  | @cons e es x y z step _ ih =>
    apply ih (transfer e b) _ cert
    cases e <;> simp_all [executes, transfer]

theorem joinSafe (paths : List (List Step))
    (cert : paths.all (fun p => p.foldl (fun acc e => transfer e acc) false) = true)
    {p x z} (mem : p ∈ paths) (h : Runs p x z) : z ≠ .missing :=
  safe h false (by simp) (List.all_eq_true.mp cert p mem)

example : Runs [.present, .unknown] .saved .missing :=
  .cons (y := .saved) (by simp [executes]) (.cons (y := .missing) trivial (.nil _))

open IvarInduction

theorem savedRead (s : Frame)
    (reach : Reach (fun t => t = (.missing, .missing)) (edge true) s)
    (paths : List (List Step))
    (cert : paths.all (fun p => p.foldl (fun acc e => transfer e acc) false) = true)
    {p x} (mem : p ∈ paths) (h : Runs p x s.1) : s.1 = .saved := by
  have present := joinSafe paths cert mem h
  have persisted := guarded s reach
  cases eq : s.1 <;> simp_all

#print axioms savedRead
end Sigfactory.IvarReadGuard
