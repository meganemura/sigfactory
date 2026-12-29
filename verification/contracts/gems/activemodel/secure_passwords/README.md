# Secure passwords

What `has_secure_password` gives a model, and what `authenticate` gives.

```ruby
customer.password = "right"
customer.authenticate("right") # the customer
customer.authenticate("wrong") # false
```

- The model gains, among others, `password`, `password=`, `password_confirmation`, `password_challenge`, their writers, `authenticate_password`, `password_salt`, and `password_reset_token` (which a class with no `generates_token_for`, as one of Active Model alone, answers with `NoMethodError`). For `password` alone it also gains `authenticate`; `has_secure_password :recovery`, whose name is a Symbol, gives `authenticate_recovery` and no `authenticate`.
- `password = nil` takes the digest away, an empty text changes nothing, and any other text makes a new digest.
- `authenticate` gives the record for the text that its digest was made of, and `false` for any other or where there is no digest. It never gives `true` or `nil`.
- The checks that `has_secure_password` adds pass with a digest, a password that is blank or has at most 72 bytes, and a confirmation that is `nil` or repeats the password. A `password_challenge` that is not `nil` must be the password that was saved. `validations: false` leaves these checks out. The length is asked of a password that is `present?` alone, so 73 spaces pass.
- Without the bcrypt gem `has_secure_password` raises `LoadError` while the class loads.

`authenticate_by`, which gives the record or `nil`, is the contract [password_finders](../../activerecord/password_finders/README.md).

## What it writes

Nothing. The contract writes no signature, and the gem ships no type from it.
`authenticate` stays `untyped` in an app: its type would be the model or `false`, and it needs a rule for the methods that a module with no name defines.

## What it stands on

- The marker lines of `stands_on`: `has_secure_password` adds the checks, and the module that it includes defines the methods, with `self` as the last part of the `&&` in `authenticate_password`.
- `secure_passwords_conformance.rb` gives models of its own a password on the bundle's own Active Record, with a table in memory. A digest of its own stands for bcrypt, which a bundle may not hold. Where the bundle does not hold it, the run also holds that its lack raises.

## What Lean proves

- `an_empty_text_lets_nobody_in`, whatever was assigned before.
- `the_last_password_counts` and `one_password`: at most one text gives the record.
- `valid_has_a_password`: a record that is valid by these checks has a digest.
- `agrees_sound`: the checker that `certify` asks about one run holds each row to the model's.

## What it assumes

- The model speaks of a new record, the four texts of the conformance and their kind (a text that is empty, one that fits in 72 bytes, and one that does not and is not blank), and `password` as the name. Of any other option, state, adapter, or type of value it says nothing.
- Each text is in UTF-8 and valid in it.
- No text holds a null byte, for which bcrypt raises `ArgumentError`. The conformance's own digest takes one, so the run does not show it.
- No text is longer than 72 bytes where `authenticate` is asked: bcrypt reads the first 72 bytes alone, of the text that a digest is made of and of the one it is asked for. For such texts a digest answers `true` for its own and `false` for any other.
- No `password_challenge` is given. The model has none; the conformance holds that a wrong one makes the record invalid and the right one does not.
- The model defines none of these methods for itself, and no other validation.
