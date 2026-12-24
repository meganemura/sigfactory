# GraphQL arguments

What the `resolve` of a GraphQL mutation or resolver gets for each argument it declares, and what the readers of an input object give: `argument :count, Integer`.

## What it gives

The keyword or the reader gives a value of one class, whatever the query sent, and nil only where the argument may be null.

| Type | The class |
| --- | --- |
| `Int` | `Integer` |
| `Float` | `Float` |
| `String`, `ID` | `String` |
| `Boolean` | `TrueClass` or `FalseClass` |
| `ISO8601Date` | `Date` |
| `ISO8601DateTime` | `Time` |
| an enum | the class of one of its values |

A list is not here, since a variable inside it can bring a nil that no declaration says. `JSON` and `BigInt` are not either.

## What the gem ships

The contract writes no signature. It ships as `forwards "GraphQL::Schema::Resolver#call_resolve"`: that method hands the arguments to `resolve`. The gem types the keywords and the readers only where the app holds the reviewed bodies of every method of `by:`, and only where the app turns the types on (`Sigfactory.infer_types`). Elsewhere `sigfactory untyped` gives the reason for each argument.

## What it stands on

- The marker lines of `stands_on` in the locked graphql: every body between the query and the method. They are how the validation refuses a value, how the variables and the literals become a hash, how each type casts, how an input object is made, and how the field, its extensions, and the resolver hand the arguments on.
- What the booted app holds, which the gem asks (`lib/sigfactory/booted/graphql_arguments.rb`): no class of the app defines a method on that way, no schema gives a value of its own for an error, and the validation of each schema is the library's, with `allow_legacy_invalid_variable_usages` set to false. Without that setting a query can bring a nil to a required argument, so the gem types only the optional ones.
- What the app's texts say (`lib/sigfactory/rails/graphql_uses.rb`): no place declares an argument after the boot, turns the validation off, or calls `resolve` or a method on the way to it with values of its own.
- `graphql_arguments_conformance.rb` runs on the locked archive of graphql. For each type it declares a required and an optional argument on a mutation, on a Relay mutation, and in an input object. It sends each 15 literals and 14 values under 24 variable types, in the operation and in a fragment that two operations share, and hands over the classes that arrived. It also shows that a schema without the setting gives a required argument nil.

`verification/graphql/arguments_conformance.rb` holds the two readers of the gem to real queries: 47 small apps, 36 of which let another value in.

## What Lean proves

- `got_fits`: while the validation runs, a method gets the class of its argument, and nil only where the argument may be null.
- `unvalidated_fits`: with no validation the class still holds once nil is allowed, which is why an optional argument keeps its type.
- `no_validation_lets_nil_in`: a required argument is nil for a value that the cast does not read and no validation refused.
- `agrees_sound`: the checker that `certify` asks about one run holds each class that the conformance saw to the type.
