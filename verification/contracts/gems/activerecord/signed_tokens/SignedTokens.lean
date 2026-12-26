/- What signed_id, generate_token_for, and find_by_token_for give, for
   every application.

   Both end in `generate` of the class's verifier. Its own `generate`
   encodes what the serializer gives and adds the separator and the digest
   to that text, so the value is a text, whatever the serializer and the
   digest are (`generate_gives_a_text`). A verifier that is another object
   gives any value, which is why the types stand on the gate
   (`another_verifier_may_give_anything`). A token's own definition gives
   back what the finder it was handed gives, or nil (`resolve_gives_the_found`).
   Ruby decodes the shipped types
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

/-- `resolve_token`: the id a text holds, if it holds one, goes to the
    finder, and what that finds is given where its payload is the text's. -/
def resolve {Id Record : Type} (held : Option Id) (find : Id → Option Record) (same : Record → Bool) : Option Record :=
  (held.bind find).filter same

theorem resolve_gives_the_found {Id Record : Type} (held : Option Id) (find : Id → Option Record) (same : Record → Bool)
    (record : Record) (h : resolve held find same = some record) : ∃ id, held = some id ∧ find id = some record := by
  simp only [resolve, Option.filter_eq_some_iff, Option.bind_eq_some_iff] at h
  exact h.1

/-- The result a shipped type writes. -/
inductive Result where
  | text | found | other
  deriving DecidableEq

def texts : List String := ["ActiveRecord::SignedId#signed_id", "ActiveRecord::TokenFor#generate_token_for"]

def finders : List String :=
  ["ActiveRecord_Relation", "ActiveRecord_AssociationRelation", "ActiveRecord_Associations_CollectionProxy", "<<self"].map (· ++ "#find_by_token_for")

/-- The result the bodies give for a member. -/
def given (name : String) : Result :=
  if texts.contains name then .text else if finders.contains name then .found else .other

/-- Every member is there, and each names what its bodies give. -/
def agrees (rows : List (String × Result)) : Bool :=
  (texts ++ finders).all (fun name => rows.any (·.1 == name)) && rows.all (fun row => row.2 = given row.1 && row.2 ≠ .other)

theorem agrees_sound (rows : List (String × Result)) (h : agrees rows = true) : ∀ row ∈ rows, row.2 = given row.1 ∧ row.2 ≠ .other := by
  simp only [agrees, Bool.and_eq_true, List.all_eq_true, decide_eq_true_eq] at h
  exact fun row member => h.2 row member

end Sigfactory.SignedTokens
