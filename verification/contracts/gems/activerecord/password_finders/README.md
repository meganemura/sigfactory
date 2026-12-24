# Password finders

What a model with `has_secure_password` gives for `User.active.authenticate_by(email: email, password: password)` and for `User.find_by_password_reset_token(token)`.

## What the gem ships

- `authenticate_by` on a model gives a record of the model or `nil`.
- `find_by_<name>_reset_token`, which `has_secure_password` makes, gives the same.
- A relation, an association's relation, and a collection of the model answer both by running the class's method within their own scope, so they have the same types there.

The arguments stay `untyped`.

## What it stands on

- The marker lines of `stands_on` in the locked Active Record and Active Model. `authenticate_by` gives the record that `find_by` found, or `nil`; what the `authenticate_<name>` methods give is counted and dropped. The other finder gives what `find_by_token_for` gives.
- Each model of `password_models` in the booted application answers `authenticate_by` with Active Record's def and has an attribute whose name ends in `_digest`, and no relation class of it answers the name itself. Each row of `password_tokens` names a model and a password whose finder `has_secure_password` made.
- A file of the application that defines either name on any class takes the type away (`kept_names:`), and so does one that gives a model a `find_by` or a `find_by_token_for` of its own (`calls:`).
- `password_finders_conformance.rb` asks a model of its own with a right password, a wrong one, one of nobody, and a blank one, on the class, on a relation, on an association's relation, and on a collection.

## What Lean proves

- `gives_the_found`: whatever a call gives is what the finder found.
- `a_scope_gives_the_found`: a record that a scope's call gives is one of the model's rows.
- `agrees_sound`: the checker that `certify` asks about one run holds each value to the model's.
