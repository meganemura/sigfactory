/- What signed_id and generate_token_for give, for every application.

   Both end in `generate` of the class's verifier. Its own `generate`
   encodes what the serializer gives and adds the separator and the digest
   to that text, so the value is a text, whatever the serializer and the
   digest are (`generate_gives_a_text`). A verifier that is another object
   gives any value, which is why the types stand on the gate
   (`another_verifier_may_give_anything`). Ruby decodes the shipped types
   of one run. -/
namespace Sigfactory.SignedTokens

/-- A value of Ruby: a text, or anything else. -/
inductive Value where
  | text (held : String)
  | other
  deriving DecidableEq

/-- The verifier a class signs with: Active Support's own, with its
    encoding and its digest, or any object with a `generate`. -/
inductive Verifier (Payload : Type) where
  | plain (encode : Payload → String) (digest : String → String)
  | another (generate : Payload → Value)

def generate {Payload : Type} : Verifier Payload → Payload → Value
  | .plain encode digest, payload => .text (encode payload ++ "--" ++ digest (encode payload))
  | .another run, payload => run payload

/-- Whether the gate holds for a verifier. -/
def isPlain {Payload : Type} : Verifier Payload → Bool
  | .plain _ _ => true
  | .another _ => false

theorem generate_gives_a_text {Payload : Type} (verifier : Verifier Payload) (payload : Payload) (h : isPlain verifier = true) :
    ∃ held, generate verifier payload = .text held := by
  cases verifier with
  | plain encode digest => exact ⟨_, rfl⟩
  | another run => simp [isPlain] at h

theorem another_verifier_may_give_anything (value : Value) : ∃ verifier : Verifier Unit, generate verifier () = value :=
  ⟨.another fun _ => value, rfl⟩

/-- The result a shipped type writes. -/
inductive Result where
  | text | other
  deriving DecidableEq

def members : List String := ["signed_id", "generate_token_for"]

/-- Both members are there, and each names a String. -/
def agrees (rows : List (String × Result)) : Bool :=
  members.all (fun name => rows.any (·.1 == name)) && rows.all (fun row => members.contains row.1 && row.2 = .text)

theorem agrees_sound (rows : List (String × Result)) (h : agrees rows = true) : ∀ row ∈ rows, row.2 = .text := by
  simp only [agrees, Bool.and_eq_true, List.all_eq_true, decide_eq_true_eq] at h
  exact fun row member => (h.2 row member).2

end Sigfactory.SignedTokens
