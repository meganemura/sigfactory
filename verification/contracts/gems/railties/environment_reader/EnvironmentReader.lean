/- What the questions of `Rails.env` give, for every name of an
   environment.

   The object keeps, for each default environment, whether its own name is
   that one, and whether it is one of the local two. So each question gives
   a truth value whatever the name is. A name that is no default one is
   asked by comparing the texts. -/
namespace Sigfactory.EnvironmentReader

def defaults : List String := ["development", "test", "production"]
def locals : List String := ["development", "test"]

/-- What the object keeps once it is made with a name. -/
structure Kept where
  name : String
  development : Bool
  test : Bool
  production : Bool
  local_ : Bool

def make (name : String) : Kept :=
  { name, development := name == "development", test := name == "test", production := name == "production", local_ := locals.contains name }

/-- A question answers from what is kept, or by comparing the name. -/
def ask (env : Kept) (question : String) : Bool :=
  if question = "development" then env.development
  else if question = "test" then env.test
  else if question = "production" then env.production
  else if question = "local" then env.local_
  else env.name == question

/-- A question about any environment but `local` gives what a comparison of
    the names gives, whether the library keeps the answer or not. -/
theorem a_question_compares_the_names (name question : String) (h : question ≠ "local") : ask (make name) question = (name == question) := by
  unfold ask make
  by_cases d : question = "development"
  · simp [d]
  · by_cases t : question = "test"
    · simp [t]
    · by_cases p : question = "production"
      · simp [p]
      · simp [d, t, p, h]

/-- `local?` holds for the two local environments alone. -/
theorem local_holds_for_two (name : String) : ask (make name) "local" = true ↔ name = "development" ∨ name = "test" := by
  simp [ask, make, locals]

/-- The four questions of the library, in the order the conformance asks. -/
def answers (name : String) : List Bool := ["development", "test", "production", "local"].map (ask (make name))

/-- The checker `certify` asks: the run made one environment named
    `development`, then one named `preview`, and asked it for `preview?` and
    `staging?`. -/
def agrees (classes : List String) (asked written own : List Bool) : Bool :=
  classes == ["ActiveSupport::EnvironmentInquirer", "ActiveSupport::EnvironmentInquirer"] && asked == answers "development" &&
    written == answers "preview" && own == ["preview", "staging"].map (ask (make "preview"))

theorem agrees_sound (classes : List String) (asked written own : List Bool) (h : agrees classes asked written own = true) :
    (∀ name ∈ classes, name = "ActiveSupport::EnvironmentInquirer") ∧ asked = answers "development" ∧ written = answers "preview" := by
  simp only [agrees, Bool.and_eq_true, beq_iff_eq] at h
  obtain ⟨⟨⟨c, a⟩, w⟩, _⟩ := h
  exact ⟨by simp [c], a, w⟩

end Sigfactory.EnvironmentReader
