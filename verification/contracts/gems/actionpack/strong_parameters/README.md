# Strong parameters

What a controller reads from a request: `params`, a raw read with `[]`, and `expect` with one symbol or a hash of field lists.

## What it writes

- `ActionController::Base#params` (and `ActionController::API#params` when an API controller is there) gives `ActionController::Parameters`.
- `Parameters#[]` gives `parameter_value`: a scalar, a nested `Parameters`, an array, or nil.
- `Parameters#expect` with one symbol gives `scalar_parameter`: one of the permitted scalar classes, and never nil. A missing or blank value raises, and `false` stays.
- `Parameters#expect` also takes a hash from symbols to lists of symbols. Its result stays untyped because the hash type says neither how many keys it holds nor which lists are empty. One key can give parameters or an array of scalars. Several keys give an array of results.
- `Object#presence` gives `self?`.
- `Parameters#include?`, with `key?`, `has_key?`, and `member?`, gives `true` or `false`, as Ruby's own `Hash#key?` does. `Parameters#to_h` gives a hash with indifferent access, or raises where nothing was permitted.
- `Parameters#permit`, `merge`, `reverse_merge` with its second name `with_defaults`, `compact`, `slice`, `except` with its second name `without`, and `extract!` give `ActionController::Parameters`. So do `select` and `reject` with a block; without one, the call has no type.
- `Parameters#to_s` gives a String: it hands the call to the hash in `@parameters`, whose `to_s` Ruby writes.
- Each controller whose ancestry reaches `ActionController::Base` or `ActionController::API` through the application's own files is declared with its parent.

## What it stands on

- The marker lines of `stands_on` in the locked Action Pack, Active Support, and rack-test, each in a reviewed or observed method.
- `ActionController::Parameters::PERMITTED_SCALAR_TYPES`, read from the locked source. The contract stops when the source lists other classes than `SCALARS`.
- `strong_parameters_conformance.rb` runs each case of the model through the gems' own `Parameters`, and a query and a JSON request through a controller.

## Why it is right

`StrongParameters.lean` proves that a successful `expect` in the model returns a scalar other than nil (`success_has_scalar`).
For the alias it has a checker, `accepts table names`, with two theorems for every table and alias: an accepted alias names every class of the table that a success can return (`accepted_covers`), and nothing else (`accepted_exact`).

`certify` in `strong_parameters.rb` hands the checker the table as the read of the locked source gave it and the alias as the written RBS holds it.
The two sides come from two places: the generator writes the alias from `SCALARS`, and the table comes from the source.
`strong_parameters_certificate_test.rb` shows that Lean refuses an alias that lost a class, changed a class, or gained one.

## What it assumes

- Request values are standard parsed HTTP parameters or permitted scalar objects.
- No custom parameter parser, no forced replacement of the parameters, and no overriding dispatch.

The other contracts about controllers ask this one whether the controllers stand: `page.wrote("strong_parameters")`.
