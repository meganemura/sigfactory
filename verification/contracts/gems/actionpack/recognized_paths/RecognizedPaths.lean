/- The parameters a route gives a path, for every application.

   `recognize_path_with_request` asks each route that matches the path, in
   order. A route to a controller gives the Hash that the router merged. A
   route to an engine asks the engine's own routes the same question, and
   goes on where they give none. Where no route gives one, the outer call
   raises. So `recognize_path` gives a Hash or raises
   (`recognized_is_a_hash`). -/
namespace Sigfactory.RecognizedPaths

/-- What a call ends with. -/
inductive End where
  | hash | nothing | raised
  deriving DecidableEq

/-- A route that matches the path: one to a controller, which may be
    missing, one to an engine with its own routes, or one to any other
    application, which gives nothing. -/
inductive Route where
  | controller (present : Bool)
  | engine (routes : List Route)
  | other

mutual
/-- What one route settles, or none where the next one is asked. -/
def settle : Route → Option End
  | .controller true => some .hash
  | .controller false => some .raised
  | .engine routes => match walk routes with
    | .nothing => none
    | given => some given
  | .other => none

/-- The walk of `recognize_path_with_request` with `raise_on_missing: false`. -/
def walk : List Route → End
  | [] => .nothing
  | route :: rest => (settle route).getD (walk rest)
end

/-- `recognize_path`: a walk that found nothing raises. -/
def recognize (routes : List Route) : End :=
  if walk routes = .nothing then .raised else walk routes

theorem recognized_is_a_hash (routes : List Route) : recognize routes = .hash ∨ recognize routes = .raised := by
  unfold recognize
  cases walk routes <;> simp

/-- The conformance's calls: only the path that no route takes raised. -/
def agrees (rows : List (String × End)) : Bool :=
  !rows.isEmpty && rows.all fun row => row.2 = if row.1 = "a_path_no_route_takes" then .raised else .hash

theorem agrees_sound (rows : List (String × End)) (h : agrees rows = true) :
    ∀ row ∈ rows, row.2 = if row.1 = "a_path_no_route_takes" then .raised else .hash := by
  simp only [agrees, Bool.and_eq_true, List.all_eq_true, decide_eq_true_eq] at h
  exact h.2

end Sigfactory.RecognizedPaths
