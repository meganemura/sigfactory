import Promises
/-
  An object that takes a module while the program runs (checks.rb, "extend").
  Asked of Promises.lean at 5c2a40c34.
-/
open Sigfactory.Promises

namespace Extended

abbrev int : Cls := 0
abbrev user : Cls := 1
abbrev guest : Cls := 2
abbrev bell : Cls := 3
abbrev loud : Cls := 4
abbrev main : Cls := 5
abbrev show_ : Name := 0
abbrev ring : Name := 1

/-- `ring(Guest.new.extend(Loud))`. Bell#show takes an Integer (def 0),
    Guest#show a User (def 1), and `ring` checks for Loud (def 2). -/
def text (above : List (Cls × Cls)) : Program where
  bodies := [.self, .self, .call 1 (.check 2 (.object 9 7) [loud] (.var 0)) (some [show_]) (.made int)]
  main := .call 3 .self (some [ring]) (.made guest)
  answers := [(bell, show_, 0), (guest, show_, 1), (main, ring, 2)]
  above := above

def lines : Promises := ⟨fun d => if d = 0 then some [int] else if d = 1 then some [user] else none, fun _ => none, fun _ => true⟩

/-- With the classes as their texts write them, nothing is listed, and in
    Ruby an Integer arrives at Guest#show. -/
theorem nothing_listed : ordered (text [(bell, loud)]) = true ∧ leaks (text [(bell, loud)]) lines = [] := by decide

/-- With a row for the `extend`, the call is listed. -/
theorem listed : leaks (text [(bell, loud), (guest, loud)]) lines = [.arg 1 1] := by decide

end Extended
