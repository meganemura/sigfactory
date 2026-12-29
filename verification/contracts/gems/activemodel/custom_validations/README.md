# Custom validations

What `validate :name` and `validate do ... end` do with a check of the model's own:

```ruby
class Order < ApplicationRecord
  validate :placed_in_the_past
  validate { errors.add(:note, "is empty") if note == "" }
end
```

- Each check is added to the validation chain of the class, and runs at `valid?`, and so at a `save` that validates, in the order it was added; one with `prepend: true` runs in front of those before it.
- A name is sent to the record. A block runs with the record as self, whether it takes no parameter or takes the record.
- What a check gives is dropped. The record is valid where no check that ran added an error, so a check that gives `false` refuses nothing.
- A first name of `:before`, `:after`, or `:around` is no check: `validate :after, :look` adds `look` as a callback that runs behind the checks, so the lines here say nothing of it.
- `throw :abort` ends the chain and adds no error: the checks behind it do not run, and the record is valid if none before it added one.
- `validate` raises `ArgumentError` for an option that it does not know beside a name, as in `validate :look, presence: true`.

The checks that `validates` makes are the contract [validations](../validations/README.md), and `errors.add` is [error_add](../error_add/README.md).

## What it writes

Nothing. The contract writes no signature, and the gem ships no type from it.
Self in such a block stays what the signature of `validate` in the app's bundle says, and the result of a method that is only a check stays what its body gives.

## What it stands on

- `validate` ends in `set_callback(:validate, *args, options, &block)`.
- `valid?` clears the errors, and `run_validations!` runs the chain and gives `errors.empty?`.
- `custom_validations_conformance.rb` runs the three forms and eight lists of checks on a class of its own that includes `ActiveModel::Validations`.

## What Lean proves

- `the_value_is_dropped`: whatever values the checks give, the same ones run and the same errors are there.
- `valid_without_an_abort`: with no abort, the record is valid exactly where no check that was asked added an error.
- `an_abort_hides_the_rest`: a check that aborts in silence leaves the record valid, whatever is behind it.
- `runs_on_the_record` and `agrees_sound`: the checkers that `certify` asks about one run hold what it saw to the model's.

## What it assumes

- The first name that `validate` is given is none of `:before`, `:after`, and `:around`, and a block takes one parameter or none.
- The model speaks of a list of checks, each added once, with no `prepend: true`, which puts a check in front, where a check does nothing to the errors but add to them (`errors.clear` in one takes away what the others added). Of any other option, state, adapter, or type of value it says nothing.
- The class defines no `validate`, `valid?`, or `run_validations!` of its own, and has no `before_validation` or `after_validation` callback, as a model of Active Record may have. A `before_validation` that throws `:abort` makes the record invalid with no error, and an error that an `after_validation` adds makes a record of Active Record invalid, while `valid?` of Active Model alone stays `true` with that error. The conformance holds the cases of Active Model.
