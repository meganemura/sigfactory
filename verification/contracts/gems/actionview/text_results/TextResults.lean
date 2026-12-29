/- What four text helpers of Action View give, for every text.

   truncate gives nil where there is no text, and else a text that
   html_escape or html_safe marked as safe, to which the block may add.
   simple_format wraps each paragraph in an element, whose text is safe, or
   gives one empty element where there is no paragraph. pluralize writes a
   String of its own. time_ago_in_words hands on the words of the locale.
   Ruby decodes what one run saw. -/
namespace Sigfactory.TextResults

inductive Value where
  | nothing
  | safe
  | plain
  | other
  deriving DecidableEq

/-- `ERB::Util.html_escape(content)` or `content.html_safe`, by the option. -/
def marked (_escape : Bool) : Value := .safe

/-- `content << more`: a safe text stays safe, since it escapes what is added. -/
def append : Value → Value
  | .safe => .safe
  | value => value

/-- `if text ... end`, with a block or without one. -/
def truncate (present escape block : Bool) : Value :=
  if present then (if block then append (marked escape) else marked escape) else .nothing

/-- One element where there is no paragraph; else the elements of all
    paragraphs, joined and marked as safe. -/
def simpleFormat (paragraphs : Nat) : Value :=
  match paragraphs with
  | 0 => .safe
  | _ + 1 => .safe

/-- A call of one of the helpers, by what its body asks. -/
inductive Call where
  | truncate (present escape block : Bool)
  | pluralize
  | simpleFormat (paragraphs : Nat)
  | timeAgo (words : Value)
  deriving DecidableEq

def gives : Call → Value
  | .truncate present escape block => truncate present escape block
  | .pluralize => .plain
  | .simpleFormat paragraphs => simpleFormat paragraphs
  | .timeAgo words => words

theorem truncate_gives_nil_only_for_none (present escape block : Bool) : gives (.truncate present escape block) = .nothing ↔ present = false := by
  cases present <;> cases block <;> simp [gives, truncate, marked, append]

/-- Turning the escape off changes what the text holds, and not that it is
    marked as safe. -/
theorem truncate_is_safe (escape block : Bool) : gives (.truncate true escape block) = .safe := by
  cases block <;> rfl

theorem simple_format_is_safe (paragraphs : Nat) : gives (.simpleFormat paragraphs) = .safe := by
  cases paragraphs <;> rfl

/-- The words of the locale decide what time_ago_in_words gives, so its
    type stands on the locale files. -/
theorem time_ago_hands_on_the_words (words : Value) : gives (.timeAgo words) = words := rfl

/-- What the conformance saw: each call with what it gave. -/
def agrees (seen : List (Call × Value)) : Bool :=
  !seen.isEmpty && seen.all (fun row => decide (row.2 = gives row.1))

theorem agrees_sound (seen : List (Call × Value)) (h : agrees seen = true) : ∀ row ∈ seen, row.2 = gives row.1 := by
  simp only [agrees, Bool.and_eq_true, List.all_eq_true, decide_eq_true_eq] at h
  exact h.2

end Sigfactory.TextResults
