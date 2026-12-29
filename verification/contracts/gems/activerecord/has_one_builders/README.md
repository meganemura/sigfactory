# has_one builders

What `customer.build_card(street: "Elm")`, `customer.create_card(...)`, and `customer.create_card!(...)` take and give, for `Customer has_one :card`.

The table holds for an owner that has no card yet, or whose card can be let go:

| the call | a saved owner | an owner that is not saved |
| --- | --- | --- |
| `build_card` | a card that is not saved | the same |
| `create_card` | a card, saved where it is valid | raises `ActiveRecord::RecordNotSaved` |
| `create_card!` | a saved card; raises `ActiveRecord::RecordInvalid` where it is not valid | raises `ActiveRecord::RecordNotSaved` |

A saved owner that has a card lets go of it first, for `build_card` too: the key of the old card is set to nil and the card is saved, or it is deleted with `dependent: :destroy` or `:delete`.
Where the old card cannot be saved so, all three raise: `ActiveRecord::RecordNotSaved` where it is no longer valid, as under a `belongs_to` that is required, and `ActiveRecord::NotNullViolation` where the key may not be nil.
`create_card` and `create_card!` have saved the new card by then, so its row is in the table beside the old one.

The attributes are the ones of `Card`. A name that only `Customer` has a column of raises `ActiveModel::UnknownAttributeError`, and a name that both have goes to the card.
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
- `has_one_builders_conformance.rb` calls the three on tables of its own in memory, on both kinds of owner, with an attribute that the target has, that only the owner has, that both have, that neither has, and with a value that is not valid. It also holds that a record built on a saved owner takes the place of the one before it, whose key is cleared at once, and that the three raise where the old record cannot let go of its key.

## What Lean proves

- `owner_columns_do_not_count`: what a call gives is the same whatever columns the owner has.
- `a_record_takes_the_targets_attributes`: a call that gives a record was handed an attribute of the target.
- `build_gives_an_unsaved_record`, for a saved owner and for one that is not, and `create_bang_gives_a_saved_record`.
- `agrees_sound`: the checker that `certify` asks about one run holds each result to the model's.

## What it assumes

- The owner has no record in the association yet, or one that can be let go. The model has no field for the record that is there; the conformance holds what happens where it cannot go.
- The association has no scope, whose values would be set on the new record too, and the target defines none of these methods, `new`, or `save` for itself.
