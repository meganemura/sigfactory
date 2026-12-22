# What an argument of a GraphQL field can hold

graphql-ruby checks a query against the schema and hands each argument to a Ruby method as a keyword:

```ruby
class ProductType < Types::BaseObject
  field :reviews, [ReviewType] do
    argument :count, Integer
    argument :note, String, required: false
  end

  def reviews(count:, note: nil)
    count   # Integer
    note    # String?
  end
end
```

The same holds for the `resolve` of a mutation or a resolver, and for the readers of an input object (`input.count`, `input[:count]`).
This page is a rule on paper, from runs of graphql 2.6.17 on Ruby 3.4.10. Nothing is built yet.

It differs from the other two inputs in what it gives.
The type goes on the parameter of a method that the app itself wrote, so everything the method computes from it can have a type too.

## What the cast gives

Two scripts sent queries to a schema with each type: literals and variables, in a field, a mutation, and an input object, and variables of eight types in the place of every other type.

| Declared | The method gets |
|---|---|
| `Integer` | `Integer` |
| `Float` | `Float` |
| `Boolean` | true or false |
| `String`, `ID` | `String` |
| `ISO8601DateTime` | `Time` |
| `ISO8601Date` | `Date` |
| an enum | one of the enum's values |
| `BigInt` | `Integer`, `Float`, `BigDecimal`, or false |
| `JSON` | anything |
| a list | an `Array`, whose elements **can be nil** even for `[Integer]` |

- A required argument was never nil, and one with `required: false` is nil when the query says `null`. A default does not change that, and `replace_null_with_default: true` does.
- A default goes through the same cast. A `Time` as the default of an `ISO8601DateTime` becomes nil.
- The nil in a list comes from a variable that can be null inside a list, `[$x]`. The library accepts it with a warning.

## Where another value gets in

Each of these ran as a small schema that declares an `Integer`.

| The app | The method gets |
|---|---|
| `prepare:` on the argument, or on an argument of an input object | what the app returns |
| `load_count` in a resolver | what the app returns |
| `def prepare` in an input object | what the app returns |
| a field extension, or a field class with its own `resolve` | what the app passes on |
| `authorized?` that writes `@prepared_arguments` | what the app wrote |
| a call of the method from other code | what the caller passes |
| `rescue_from(StandardError) { "handled" }` in the schema | `"handled"`, for a null in the place of a required argument and for a value that a validator refuses |
| `validate: false` on `execute` | nil for a value of another type, also where the argument is required |
| `def self.type_error` in the schema that returns a value | that value, for an `Integer` out of range, an infinite `Float`, and a text that is no date |

These changed nothing: `ready?` and `authorized?` that write into their own `**args`, a trace that writes into the arguments, `load_count` in an object type for an argument with no `loads:`, a scalar of the app's own that is also called `Int`, and a write into a hash that an input object gives.

## The rule

The booted app holds the schema with its types, so the declaration is read there and never from the text.

**The value is what the cast gave.**

- **A1.** The type under the non-null wrapper is one of graphql-ruby's own scalars in the table but `BigInt` and `JSON`, an enum, or an input object. An enum gives the union of the classes of its values. A list has no type.
- **A2.** The argument has no `prepare` and no `loads`, and a resolver has no `load_` method for it. An input object has no `prepare` of its own.
- **A3.** Every body between the query and the method is graphql-ruby's own and one that was read: the cast of the type, the argument's, the field's, the resolver's, and the schema's `type_error`. An app's `BaseArgument` and `BaseField` that add nothing keep it so.
- **A4.** The field has only extensions on a list of graphql-ruby's own that pass the arguments on as they are.
- **A5.** The schema has no `rescue_from` whose class covers an error that the cast or a validator raises. The schema itself is asked for its handler of each.

**The method is the one that runs, and nothing else calls it with another value.**

- **B1.** For a field with no resolver, it is the method that an object of the type answers for the field's `resolver_method`. For a resolver, it is its `resolve_method`. The parameter is a keyword of the argument's `keyword`, which `as:` changes.
- **B2.** A method that several fields reach, as one of an interface or of a base mutation does, takes the union over all of them, and has no type where one of them gives none.
- **B3.** Every other call of the method counts as for a private method (`Parameters`): the checker reached it and typed what it passes, or the parameter has no type. So does a name that something may call, but for the declaration of the field itself.
- **B4.** No text writes `@prepared_arguments`, or makes an input object with `new`.

**Nothing changes the declaration after the boot.**

- **C1.** The class methods that change an argument, a field, an enum, or a schema are held as the ones of `ActiveModel::Attributes` are (`FormWrites`): in a class body that the boot ran they are part of what was read, and anywhere else they take the types of the arguments they name.

**When nil goes.**

- **N1.** The type is non-null, and no text runs a query with `validate:` that is not the literal `true`.
- **N2.** The argument has no default, or its type is no date and no time.
- **N3.** An optional argument with `replace_null_with_default: true` loses its nil under the same two.
- **N4.** An optional argument that the query leaves out is not passed. The parameter then has its own default, which is nil or a literal of the declared class. Any other default leaves it untyped.

## Open

- An argument with `loads:` gives a record of the app. It could have the model's type, through `object_from_id`, which is the app's own code. That is a rule of its own.
- A list could be typed as `Array[Integer?]`. The nil is real, and it would be a finding in every app that maps over a list, so it waits for a count on real apps.
- `def resolve(**args)` reads the keys of a hash. A hash has one type for all its values, so only named keywords have types.

## How much there is to type

Five published gems with a GraphQL API (decidim-api, -core, -meetings, and -proposals 0.32.3, and solidus_graphql_api 0.3.1) declare 125 arguments, counted from their text.

| Arguments | Count |
|---|---:|
| one of graphql-ruby's scalars | 88 |
| of these, required, with no `prepare` and no `loads` | 30 |
| a list | 6 |
| another type: an enum, an input object, JSON, or a type of the gem | 31 |

So about a quarter could have a type with no nil. Most of the other scalars could have one with nil, but for those with `prepare` or `loads` (20 arguments of any type have one).
The count reads declarations alone. How many of them reach a method as a named keyword, and how many of those methods keep the type under B3, needs a booted app.
