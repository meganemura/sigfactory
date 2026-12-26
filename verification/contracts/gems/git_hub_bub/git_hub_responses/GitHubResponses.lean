/- What a request of GitHubBub gives, for every application.

   `wrap_request` is `RETRIES.times.retry { Response.create(yield) }`,
   and `Enumerable#retry` gives what the block gave for the first element
   that did not raise, raises the last error when each one raised, and
   gives false when there is no element. The model takes the tries as a
   list of what the block did, a value or an error.

   With at least one try the result is a value of the block or an error
   (`some_try_gives_no_false`), so where every value of the block is a
   response, a request that returns gives a response
   (`a_request_gives_a_response`). With no try it is false
   (`no_try_gives_false`), which is why the type stands only where the
   booted app holds a number of tries above zero. Ruby decodes what the
   conformance saw. -/
namespace Sigfactory.GitHubResponses

/-- What a call gives: a response, false, nil, or something else. -/
inductive Kind where
  | response | no | none | other
  deriving DecidableEq, Repr

/-- `Enumerable#retry`: `last` is the last error, and the answer is a
    value or an error. -/
def retry : List (Except Nat Kind) → Option Nat → Except Nat Kind
  | [], some error => .error error
  | [], Option.none => .ok .no
  | .ok value :: _, _ => .ok value
  | .error error :: rest, _ => retry rest (some error)

theorem no_try_gives_false : retry [] Option.none = .ok .no := rfl

theorem after_an_error (tries : List (Except Nat Kind)) (error : Nat) (value : Kind)
    (h : retry tries (some error) = .ok value) : .ok value ∈ tries := by
  induction tries generalizing error with
  | nil => simp [retry] at h
  | cons first rest ih =>
    cases first with
    | ok given => simp [retry] at h; simp [h]
    | error next => simp only [retry] at h; exact List.mem_cons_of_mem _ (ih next h)

theorem some_try_gives_no_false (first : Except Nat Kind) (rest : List (Except Nat Kind)) (value : Kind)
    (h : retry (first :: rest) Option.none = .ok value) : .ok value ∈ first :: rest := by
  cases first with
  | ok given => simp [retry] at h; simp [h]
  | error next => simp only [retry] at h; exact List.mem_cons_of_mem _ (after_an_error rest next value h)

theorem a_request_gives_a_response (first : Except Nat Kind) (rest : List (Except Nat Kind)) (value : Kind)
    (made : ∀ given, .ok given ∈ first :: rest → given = .response)
    (h : retry (first :: rest) Option.none = .ok value) : value = .response :=
  made value (some_try_gives_no_false first rest value h)

/-- `valid_token?` on a response with the status: the response itself
    where the status begins with 2, false where it is 404, nil else. -/
def token (status : Nat) : Kind :=
  if status / 100 == 2 then .response else if status == 404 then .no else .none

theorem token_is_never_other (status : Nat) : token status ≠ .other := by
  unfold token; split <;> (try split) <;> simp

/-- The checkers `certify` asks about one run. -/
def requestsAgree (seen : List Kind) : Bool := seen.length == 6 && seen.all (· == .response)

def tokensAgree (seen : List (Nat × Kind)) : Bool :=
  [200, 404, 500].all (fun status => seen.any (·.1 == status)) && seen.all (fun (status, given) => given == token status)

theorem requestsAgree_sound (seen : List Kind) (h : requestsAgree seen = true) : ∀ given ∈ seen, given = .response := by
  simp only [requestsAgree, Bool.and_eq_true, List.all_eq_true, beq_iff_eq] at h
  exact h.2

theorem tokensAgree_sound (seen : List (Nat × Kind)) (h : tokensAgree seen = true) : ∀ row ∈ seen, row.2 = token row.1 := by
  simp only [tokensAgree, Bool.and_eq_true, List.all_eq_true, beq_iff_eq] at h
  exact h.2

end Sigfactory.GitHubResponses
