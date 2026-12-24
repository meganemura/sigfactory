/- What the questions about a request's verb give, for every application.

   Each question of Rack compares the request's verb with one String.
   Rails reads the verb from the env and raises unless its table of verbs
   holds it, so the verb is a String or nil, and `==` of either gives true or
   false. So each question gives a bool (`a_question_gives_a_bool`), it is
   true for the verb of its name alone (`true_for_its_own_verb`), and two
   questions are never both true (`never_two`). Ruby decodes the
   observations of one run. -/
namespace Sigfactory.RequestVerbs

/-- The verb that Rails hands on: a String of its table, or nil. -/
abbrev Verb := Option String

/-- What a value answers to `==`: a String and nil give a bool. -/
def question (name : String) (verb : Verb) : Bool := verb == some name

theorem a_question_gives_a_bool (name : String) (verb : Verb) :
    question name verb = true ∨ question name verb = false := by
  cases question name verb <;> simp

theorem true_for_its_own_verb (name : String) (verb : Verb) : question name verb = true ↔ verb = some name := by
  simp [question]

theorem never_two (first second : String) (verb : Verb) (h : question first verb = true) (k : question second verb = true) :
    first = second := by
  rw [true_for_its_own_verb] at h k
  rw [h] at k
  exact Option.some.inj k

def verbs : List String := ["GET", "HEAD", "POST", "PUT", "PATCH", "DELETE", "OPTIONS", "TRACE"]

/-- What the run saw: for each verb, the questions that gave true are the
    ones that the comparison gives, every verb was asked, and each written
    signature returns bool. -/
def agrees (seen : List (String × List String)) (written : List String) : Bool :=
  decide (seen.map (·.1) = verbs) &&
  seen.all (fun (verb, gave) => decide (gave = verbs.filter (fun name => question name (some verb)))) &&
  decide (written = List.replicate 8 "bool")

theorem agrees_sound (seen : List (String × List String)) (written : List String) (h : agrees seen written = true) :
    seen.map (·.1) = verbs ∧ (∀ row ∈ seen, row.2 = verbs.filter (fun name => question name (some row.1))) ∧
      written = List.replicate 8 "bool" := by
  simp only [agrees, Bool.and_eq_true, List.all_eq_true, decide_eq_true_eq] at h
  exact ⟨h.1.1, h.1.2, h.2⟩

end Sigfactory.RequestVerbs
