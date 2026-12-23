# Signed tokens

The texts a record signs: `customer.signed_id(purpose: :share)` and `customer.generate_token_for(:reset)`.

## What the gem ships

Both give a String, on `ActiveRecord::SignedId#signed_id` and `ActiveRecord::TokenFor#generate_token_for`. The types are the ones the gem ships (`gives`).

A model class can sign with any object that has a `generate`, so both stand on the `plain_verifiers` gate: the booted app says whether the verifiers of every Active Record class are Active Support's own `MessageVerifier`, and whether a text of the app names a place where another can come in. Where not, both stay untyped.

The methods that read a text back, `find_signed`, `find_by_token_for`, and `find_by_token_for!`, have their types from `Registry`, since each gives a record of the model. `find_signed!` has none: it gives nil for the signed id of a record that was read without its id ([the open question](../../../../../docs/open-questions/signed-id-of-a-partial-record.md)).

## What it stands on

- The marker lines of `stands_on` in the locked Active Record and Active Support: the two methods, the class's verifier, and the way of a message through `generate`, `create_message`, `encode`, and `sign_encoded`, which adds the digest to the String that Base64 made.
- `signed_tokens_conformance.rb` signs records on a table of its own in memory and reads each text back.

## What Lean proves

`SignedTokens.lean` models a verifier as Active Support's own or any object.

- `generate_gives_a_text`: Active Support's own gives a text for every payload, encoding, and digest.
- `another_verifier_may_give_anything`: with another object there is no type to write, which is why the gate is there.
- `agrees_sound`: the checker that `certify` asks about takes the shipped types only where each names a String.
