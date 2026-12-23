# Signed tokens

The texts a record signs, `customer.signed_id(purpose: :share)` and `customer.generate_token_for(:reset)`, and the record a token finds, `Customer.find_by_token_for(:reset, token)`.

## What the gem ships

The types are the ones the gem ships (`gives`).

- `signed_id` and `generate_token_for` give a String. A model class can sign with any object that has a `generate`, so both stand on the `plain_verifiers` gate: the booted app says whether the verifiers of every Active Record class are Active Support's own `MessageVerifier`, whether each token is declared by Active Record's own `TokenDefinition`, whether Base64 encodes with the defs of its gem, and whether a text of the app names a place where another can come in. A definition of an encoder's name in a text takes both types too.
- `find_by_token_for` gives a record of the model or nil, on the model's own object, its relation, its association relation, and its collection. It runs the definition of the token alone, so it stands on the `token_models` gate, which asks for the definitions and not for the verifiers: whatever id a verifier reads, `find_by` gives a record or nil.

`find_by_token_for!` is left out: it runs `find`, which a collection answers by another body.
`find_signed!` is left out too: it gives nil for the signed id of a record that was read without its id ([the open question](../../../../../docs/open-questions/signed-id-of-a-partial-record.md)).

## What it stands on

- The marker lines of `stands_on` in the locked Active Record and Active Support: the two methods, the class's verifier, and the way of a message through `generate`, `create_message`, `encode`, and `sign_encoded`, which adds the digest to the String that Base64 made.
- `signed_tokens_conformance.rb` signs records on a table of its own in memory and reads each text back.

## What Lean proves

`SignedTokens.lean` models a verifier as Active Support's own or any object.

- `generate_gives_a_text`: Active Support's own gives a text for every payload, encoding, and digest.
- `another_verifier_may_give_anything`: with another object there is no type to write, which is why the gate is there.
- `resolve_gives_the_found`: a token's own definition gives only a record that the finder gave for the id in the text.
- `agrees_sound`: the checker that `certify` asks about takes the shipped types only where each names what its bodies give.
