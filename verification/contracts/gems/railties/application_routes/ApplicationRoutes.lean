/- What a route helper called on `Rails.application.routes.url_helpers`
   gives when it returns, for every route set.

   The module is extended with the set's url helpers and, unless asked for
   none, its path helpers. A helper that a route made builds text. One that
   `direct` made hands the value of its block to `full_url_for`, which gives
   text back as it is and makes text from the other kinds, or raises, and a
   path helper cuts that text. So an answer is text whatever the block gave.
   Ruby decodes the observations of one run. -/
namespace Sigfactory.ApplicationRoutes

/-- What the block of a direct helper gives. `other` is any object, whose
    model may name no route. -/
inductive Given where
  | nothing | options | text (value : String) | symbol | list | klass | other
  deriving DecidableEq

inductive Outcome where
  | text (value : String)
  | raises
  deriving DecidableEq

/-- `full_url_for`: `built` is what the route set makes of a value that is
    no text, none where it raises. -/
def fullUrlFor (built : Given → Option String) : Given → Outcome
  | .text value => .text value
  | kind => match built kind with
    | some value => .text value
    | none => .raises

inductive Helper where
  | route (built : Option String)
  | direct (value : Given)

def call (built : Given → Option String) (shorten : String → String) (path : Bool) : Helper → Outcome
  | .route (some value) => .text value
  | .route none => .raises
  | .direct value => match fullUrlFor built value with
    | .text made => .text (if path then shorten made else made)
    | .raises => .raises

/-- A helper that does not raise gives text, whatever its route and the
    block of a direct one are. -/
theorem a_helper_gives_text (built : Given → Option String) (shorten : String → String) (path : Bool) (helper : Helper)
    (returns : call built shorten path helper ≠ .raises) : ∃ value, call built shorten path helper = .text value := by
  cases h : call built shorten path helper with
  | text value => exact ⟨value, rfl⟩
  | raises => exact absurd h returns

/-- The names the module answers: the url helpers, and the path helpers
    where it was asked for paths. -/
def answers (paths urls : List String) (withPaths : Bool) : List String := if withPaths then urls ++ paths else urls

theorem each_helper_is_answered (paths urls : List String) (name : String) (held : name ∈ paths ∨ name ∈ urls) :
    name ∈ answers paths urls true := by
  simp only [answers, ite_true, List.mem_append]
  exact held.symm

/-- Asked for no paths, it answers a path helper only where a url helper has
    the name, so that call gets no type. -/
theorem no_paths_no_path_helper (paths urls : List String) (name : String) (absent : name ∉ urls) :
    name ∉ answers paths urls false := by
  simpa [answers] using absent

/-- The checker `certify` asks: the classes the run saw are all String, the
    set and the module were the same twice, and the module made for no paths
    answered none. -/
def agrees (classes : List String) (sameSet sameModule withoutPaths : Bool) : Bool :=
  !classes.isEmpty && classes.all (· == "String") && sameSet && sameModule && !withoutPaths

theorem agrees_sound (classes : List String) (sameSet sameModule withoutPaths : Bool)
    (h : agrees classes sameSet sameModule withoutPaths = true) :
    (∀ name ∈ classes, name = "String") ∧ sameSet = true ∧ sameModule = true ∧ withoutPaths = false := by
  simp only [agrees, Bool.and_eq_true, List.all_eq_true, beq_iff_eq, Bool.not_eq_true'] at h
  exact ⟨h.1.1.1.2, h.1.1.2, h.1.2, h.2⟩

end Sigfactory.ApplicationRoutes
