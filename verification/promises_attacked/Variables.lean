import P46
/-
  Asked of verification/promises/Promises.lean at cf1378c1e, compiled as P46.
  Both are translations that its README allows and that hide a break.
-/
open Sigfactory.Promises Sigfactory.Promises.Page

namespace Attacked

/-- `show` is said to run after `set_user`, and nothing in the program calls
    it: Rails does. The read is off the list, and nothing takes its place. -/
theorem no_call_no_leak :
    leaks (program (.made Shop.nothing)) written = [.signature 11, .early 21] ∧
    leaks (program (.made Shop.nothing)) ordered_ = [.signature 11] := by decide

/-- With the call that the library makes, the place is there. -/
theorem with_the_call : leaks (program bareShow) ordered_ = [.unready 1 2, .unready 1 2, .signature 11] := by decide

/-- `def self.build(value) = new(value)` in Page, read as `Page.new(value)`.
    Vip, below Page, has an `initialize` that takes a User. -/
def build (made : Expr) : Program where
  bodies := [.self, .self]
  main := made
  answers := [(page, new_, 0), (vip, new_, 1)]
  above := [(vip, page)]
  nil := Shop.nothing

def one_line : Promises := { takes := fun d => if d = 1 then some [Shop.user] else none, gives := fun _ => none, trusts := fun _ => true }

theorem below_is_not_asked : leaks (build (.new 1 page new_ (.outer 2 none))) one_line = [] := by decide

/-- One arm for each class that self may be. -/
theorem each_class :
    leaks (build (.branch (.outer 3 none) (.new 1 page new_ (.outer 2 none)) (.new 1 vip new_ (.outer 2 none)))) one_line = [.arg 1 1] := by decide

end Attacked
