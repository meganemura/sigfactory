# Validity

`order.valid?`, `order.valid?(:shipping)`, and `address.invalid?`, on a record and on an object that includes `ActiveModel::Validations`.

## What the gem ships

`valid?` gives `bool?` (`gives`): an `around_validation` that never yields leaves nothing to give, so nil comes too.
`invalid?` gives `bool`, since it negates that.
`validate`, which Rails makes as an alias of `valid?`, gets no type here.

## What it stands on

- The marker lines of `stands_on` in the locked Active Model, Active Record, and Active Support. The checks end with `errors.empty?`. The callbacks around them give `!env.halted && yield`, and the nil they started with where an around callback never yields. A record then gives `errors.empty? && output`.
- `validity_conformance.rb` asks both questions of objects with no callbacks, objects with them, and records: with no error, with one, with a callback that throws `:abort`, with one that never yields, and with one that adds an error after.

An application that gives `run_validations!`, `errors`, `run_callbacks`, or `_run_validation_callbacks` another body takes the type of `valid?` away, and one that gives `valid?` or `invalid?` itself another body takes the type of that one.

## What it assumes

- `ActiveModel::Errors#empty?` is the one that Active Model hands to its Array, and no gem answers `run_callbacks` or `_run_validation_callbacks` on a model with a body of its own.
- No value that a `valid?` gives answers `!` with anything but `true` or `false`.

## What Lean proves

- `valid_is_nil_only_for_a_kept_block`: for an object and a record, valid? gives nil only where an around callback never yields.
- `invalid_is_never_nil`: whatever valid? gives.
- `agrees_sound`: the checker that `certify` asks about takes a run only where invalid? never gave nil, and valid? gave it only for a kept block.
