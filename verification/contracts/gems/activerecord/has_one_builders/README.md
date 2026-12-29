# has_one builders

What `customer.build_card(street: "Elm")`, `customer.create_card(...)`, and `customer.create_card!(...)` take and give, for `Customer has_one :card`.

For an owner that has no card yet, a `Card` that holds its validations alone, and a table with no constraint that refuses the row:

| the call | a saved owner | an owner that is not saved |
| --- | --- | --- |
| `build_card` | a card that is not saved | the same |
| `create_card` | a card, saved where it is valid | raises `ActiveRecord::RecordNotSaved` |
| `create_card!` | a saved card; raises `ActiveRecord::RecordInvalid` where it is not valid | raises `ActiveRecord::RecordNotSaved` |

An owner that has a card already is not in the table, since what happens hangs on the association, on `Card`, and on the database. The conformance runs these cases on a saved owner, each with the condition that it names alone. What two of them give together is left out:

- The key of the old card may be nil and nothing asks for it: the old card keeps its row with no key, at once, for `build_card` too.
- The old card is no longer valid without its owner, as under a `belongs_to` that is required: the three raise `ActiveRecord::RecordNotSaved`, and a `create_card` has saved the new row by then.
- The key may not be nil, and the association has no `dependent:`: the three raise `ActiveRecord::NotNullViolation`.
- `dependent: :destroy`: `create_card` and `create_card!` delete the old card, and the new one is there.
- A unique index on the key: `create_card` and `create_card!` raise `ActiveRecord::RecordNotUnique`, since the new row is written before the old one goes.

The attributes are the ones of `Card`. On a saved owner, a name that is an attribute of `Customer` alone raises `ActiveModel::UnknownAttributeError`, and a name that both have goes to the card.
The reader `customer.card` is the contract [singular_associations](../singular_associations/README.md).

## What it writes

Nothing. The contract writes no signature, and the gem ships no type from it, so the three methods stay `untyped` in an app.
The gem's signature of a model has the attributes that `new` takes, and typing these methods from it needs a rule for the associations whose class the booted app shows, with their options and scopes.
What is here is the model that such types would stand on, and the calls that hold it to Active Record.

## What it stands on

- `define_constructors` writes the three methods, which hand their arguments to `build`, `create`, and `create!` of the association.
- `build_record` ends in `klass.new(attributes)` of the target's class.
- A has_one raises on an owner that is not saved before it makes a record.
- `_create_record` gives the record whether it was saved or not, and raises only for `create!`.
- `has_one_builders_conformance.rb` calls the three on tables of its own in memory, on both kinds of owner, with an attribute that the target has, that only the owner has, that both have, that neither has, and with a value that is not valid. It also holds that a record built on a saved owner takes the place of the one before it, whose key is cleared at once, and it runs the cases of an owner that has a card, which stand above.

## What Lean proves

- `owner_columns_do_not_count`: what a call gives is the same whatever columns the owner has.
- `a_record_takes_the_targets_attributes`: a call that gives a record was handed an attribute of the target.
- `build_gives_an_unsaved_record`, for a saved owner and for one that is not, and `create_bang_gives_a_saved_record`.
- `agrees_sound`: the checker that `certify` asks about one run holds each result to the model's.

## What it assumes

- The model speaks of an owner with no record in the association, one attribute, and a target whose validations alone may refuse it: no callback, no constraint of the table. Of any other option, state, adapter, or type of value it says nothing.
- The association has no scope, whose values would be set on the new record too, and the target defines none of these methods, `new`, or `save` for itself.
