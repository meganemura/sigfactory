import RenderExit

namespace Sigfactory.RenderBuffer
open ControllerRenders RenderExit

-- Exit is the current buffer binding, independent of helper return value.
inductive Step where
  | keep
  | replace (x : Exit)
  | fail
  | seq (first next : Step)
  | catchError (body handler : Step)
  | restore (body : Step)

def run : Step → Exit → Bool × Exit
  | .keep, x => (false, x)
  | .replace y, _ => (false, y)
  | .fail, x => (true, x)
  | .seq a b, x =>
    let r := run a x
    if r.1 then r else run b r.2
  | .catchError a b, x =>
    let r := run a x
    if r.1 then run b r.2 else r
  | .restore a, x => ((run a x).1, x)

-- restore stands for an unconditional, non-raising ensure using
-- the original binding, never for an arbitrary ensure.
def framed : Step → Bool
  | .keep | .fail | .restore _ => true
  | .replace _ => false
  | .seq a b | .catchError a b => framed a && framed b

theorem preserves (s : Step) (ok : framed s = true) (x : Exit) :
    (run s x).2 = x := by
  induction s generalizing x with
  | keep | fail | restore => rfl
  | replace => contradiction
  | seq a b ha hb | catchError a b ha hb =>
    simp only [framed, Bool.and_eq_true] at ok
    simp only [run]
    split <;> simp [ha ok.1, hb ok.2]

theorem normal (s : Step) (ok : framed s = true) (n : Nat)
    (out : Exit) (done : run s (.buffer n) = (false, out)) (priority : Value) :
    isString (renderToBody .nil_ (template false out) priority) = true := by
  have same := preserves s ok (.buffer n)
  rw [done] at same
  change out = .buffer n at same
  rw [same, template_check]
  rfl

def dirty := Step.seq (.replace (.raw (.other 1))) .fail
example : run (.catchError dirty .keep) (.buffer 0) = (false, .raw (.other 1)) := rfl
example : framed (.catchError (.restore dirty) .keep) = true := rfl
#print axioms normal
end Sigfactory.RenderBuffer
