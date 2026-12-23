# Error messages

`errors.full_messages` gives an `Array`, with one message for each error.
What it holds stays untyped: `errors.add(:base, 7)` puts an Integer there.

## What it stands on

- `initialize` puts an `Array` in `@errors`, and a dup the copy that `Array#deep_dup` makes.
- `full_messages` maps that `Array`, and Ruby's own `map` answers.
- `copy!` puts there what another object gives, whatever that is.

## Why it is right

`ErrorMessages.lean` models the collection under any list of steps. `holds_a_list` says that it stays a list where no `copy!` ran, and `copy_may_break_it` that one is enough to change it.

## Where the type goes

- A file of the app calls `copy!`, or writes `@errors` on such an object.
- A file puts another `full_messages`, `errors`, `map`, or `deep_dup` in place, on a class or on one object. `errors.objects` hands the `Array` out, so its methods count too.
