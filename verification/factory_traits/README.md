# The record that a call with named traits gives

`create(:user, :banned)` is a saved `User` where the traits it names leave the save, also when another trait of the factory takes it away.

## Conditions

1. The `to_create` and the constructor of a call are the last ones that a base trait, the factory, or an added trait sets, else the parent's. The callbacks are all of them. So each comes from the factory alone or from one named trait, and it is enough to ask each trait alone.
2. The overload that lists traits also takes a call with none, so the factory alone must be as near to a saved record.
3. A trait that names another trait finds a body that depends on the factory that ran first with it. It stands in no list, and where it is a global trait it takes the saved record from a call with any traits too.
4. A call whose traits the text does not show may name any trait: a variable, a computed name, or a splat (`create(:user, *names)`).
5. A callback before the save may give the one record another `save!` (`def user.save!`, `define_singleton_method`, `extend`). The reading of callbacks by name does not see it.

## Files

- `random_definitions.rb`: random definitions with parents, base traits, global traits, traits that name others, and callbacks, each run in a fresh process after other factories.
- `forms.rb`: 18 definitions made to get past the reading.
- `calls.rb`: the type a checker gives 33 ways to write the call.

The random definitions did not catch a reading without condition 2 or 3 on their own; `forms.rb` catches both.
