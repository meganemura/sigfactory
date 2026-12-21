import FormatJson

namespace Sigfactory.RenderExit
open ControllerRenders FormatRender

-- A normal compiled-method exit, including early returns and ensure.
-- A genuine OutputBuffer uses the standard String conversion.
inductive Exit where
  | buffer (text : Nat)
  | raw (v : Value)

def template (supplied : Bool) (e : Exit) : Value :=
  if supplied then .nil_ else
    match e with
    | .buffer n => .string n
    | .raw v => v

-- Normal completion of the stock JSON renderer. The bit records the
-- final present? test, not whether a callback key was supplied.
def json (present : Bool) (text : Nat) (arg encoded : Value) : Value :=
  if present then .string text else FormatJson.source arg encoded

theorem json_check (present : Bool) (text : Nat) (a enc v p : Value) :
    safe (json present text a enc) v p =
      (present || isString a || safe enc v p) := by
  cases present
  · exact FormatJson.obligation a enc ⟨[], false, .nil_, v, p⟩
  · rfl

-- A top-level template whose result reaches the view unchanged.
-- The predicate over exits may overapproximate all feasible paths.
def passes (p : Value) : Exit → Bool
  | .buffer _ => true
  | .raw v => if truthy v then isString v else allowed p

theorem template_check (e : Exit) (p : Value) :
    isString (renderToBody .nil_ (template false e) p) = passes p e := by
  rw [exact_body]
  cases e with
  | buffer => rfl
  | raw v => cases v <;> rfl

theorem template_normal (exits : Exit → Prop) (e : Exit) (p out : Value)
    (chain : List Bool) (stops : Bool)
    (all : ∀ x, exits x → passes p x = true) (reach : exits e)
    (returned : forwards chain (render stops (renderToBody .nil_ (template false e) p)) =
      .returns out) : isString out = true := by
  have h := forwards_give_the_inner_result chain _ out returned
  rw [render_gives_what_it_assigned stops _ out h, template_check]
  exact all e reach

example : template true (.buffer 0) = .nil_ := rfl
example : passes .nil_ (.raw (.other 1)) = false := rfl
#print axioms template_normal
#print axioms json_check
end Sigfactory.RenderExit
