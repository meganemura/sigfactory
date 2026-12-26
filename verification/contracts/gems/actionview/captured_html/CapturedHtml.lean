/- What `capture` and `sanitize` give, for every block and every sanitizer.

   `capture` looks at one value: the text that the block wrote, where it
   wrote one, or what the block ended with. Its last `case` gives a buffer
   for each kind of text and nil for every other value. `sanitize` gives
   nil for nil, and else what `html_safe` of a text gives, a buffer. -/
namespace Sigfactory.CapturedHtml

inductive Value where
  | buffer | nothing | other
  deriving DecidableEq

/-- The values that `capture` tells apart. -/
inductive Ending where
  | output | safe | text | other
  deriving DecidableEq

/-- The last `case` of the body. -/
def shown : Ending → Value
  | .output => .buffer
  | .safe => .buffer
  | .text => .buffer
  | .other => .nothing

/-- The whole body: `wrote` is whether the block wrote a text, and `same`
    whether it ended with the view's own buffer. What a buffer captured is
    a safe text. -/
def capture (wrote same : Bool) (ending : Ending) : Value :=
  shown (if same then .safe else if wrote then .safe else ending)

theorem capture_gives_no_other (wrote same : Bool) (ending : Ending) : capture wrote same ending ≠ .other := by
  cases wrote <;> cases same <;> cases ending <;> decide

/-- `sanitize`, by whether the sanitizer gave a text. -/
def sanitize (text : Bool) : Value := if text then .buffer else .nothing

theorem sanitize_gives_no_other (text : Bool) : sanitize text ≠ .other := by
  cases text <;> decide

def captured : List Value :=
  [capture true false .output, capture false true .output, capture false false .output, capture false false .safe,
   capture false false .text, capture false false .other, capture false false .other, capture false false .other]

def sanitized : List Value := [sanitize true, sanitize true, sanitize true, sanitize false]

def agrees (blocks texts : List Value) : Bool := blocks == captured && texts == sanitized

theorem agrees_sound (blocks texts : List Value) (h : agrees blocks texts = true) :
    blocks = captured ∧ texts = sanitized := by
  simpa [agrees] using h

end Sigfactory.CapturedHtml
