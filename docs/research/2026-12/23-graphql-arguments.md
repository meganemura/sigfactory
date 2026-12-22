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
A review ran 32 more schemas against its first text, and 24 gave another class or a nil. The rule below is the second text.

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
- A default goes through the same cast, which reads what it does not know as nil: `"3"` for an `Integer`, a `Time` for an `ISO8601DateTime`. Nothing says so at boot.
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
| `query.validate = false`, `static_validator:`, or the library's own `run_graphql_field` in a test | nil where the argument is required |
| `field.resolve(object, { count: "x" }, context)`, `resolve_with_support`, or `call_resolve` | what the caller passes, with no call of the method in sight |
| `extras: [:path]` on a field with an argument called `path` | the path of the query, an `Array` |
| two definitions of one argument, with a `visible?` that picks one | the class of either |
| a value of an enum declared with `value: nil` | nil, also where the argument is required |
| `def count` or `def [](name)` in an input object, or `overwrite_argument` | what the app returns or writes |
| `use GraphQL::Execution::Next` | a default with no cast, and more: other bodies run |

These changed nothing: `ready?` and `authorized?` that write into their own `**args`, a trace that writes into the arguments, `load_count` in an object type for an argument with no `loads:`, a scalar of the app's own that is also called `Int`, and a write into a hash that an input object gives.

## The rule

The booted app holds the schemas with their types, so a declaration is read there and never from the text.
Where a condition asks for a name in the texts, any spelling counts: a call, a symbol, or a string.

**The value is what the cast gave.**

- **A1.** The type under the non-null wrapper is one of graphql-ruby's own scalars in the table but `BigInt` and `JSON`, an enum, or an input object. An enum gives the union of the classes of its values, nil among them, and none where the app defines its `enum_values`. A list has no type.
- **A2.** Every definition of the argument counts (`all_argument_definitions`), and their types join.
- **A3.** The argument has no `prepare` and no `loads`, and a resolver has no `load_` method for it. An input object has no `prepare` of its own.
- **A4.** Every body between the query and the method is graphql-ruby's own and one that was read: the cast of the type, the argument's, the field's, the resolver's, and the schema's `type_error`. An app's `BaseArgument` and `BaseField` that add nothing keep it so.
- **A5.** The field has only graphql-ruby's own extensions, for connections, for scopes, and for subscriptions. Each passes the arguments on, and their hash is frozen.
- **A6.** No extra of the field or of an extension has the keyword of the argument.
- **A7.** No schema has a `rescue_from` whose class covers an error that the cast or a validator raises. The schema itself is asked for its handler of each.
- **A8.** Each default is cast in the booted app, and the class of what comes out joins the type. The default of an input object goes through the arguments inside it, and what they get joins theirs.

**The method is the one that runs, and nothing else hands it a value.**

- **B1.** For a field with no resolver, it is the method that an object of the type answers for the field's `resolver_method`. For a resolver, it is its `resolve_method`. The parameter is a keyword of the argument's `keyword`, which `as:` changes.
- **B2.** A method that several fields reach, as one of an interface or of a base mutation does, takes the union over all of them, and has no type where one of them gives none.
- **B3.** Every other call of the method counts as for a private method (`Parameters`): the checker reached it and typed what it passes, or the parameter has no type. So does a name that something may call, but for the declaration of the field itself. A call that shows it has no keyword and no splat gives the parameter nothing.
- **B4.** No text, a test among them, calls into the middle: `resolve_with_support`, `call_resolve`, and a `resolve` with arguments on a receiver that is not known to be no field and no resolver.
- **B5.** No text writes `@prepared_arguments`.
- **B6.** A reader of an input object has the type where the reader, `[]`, and `initialize` are graphql-ruby's own on the class, and no text makes one with `new`, names `overwrite_argument`, or names `@ruby_style_hash`.

**Nothing changes the declaration after the boot, and every schema is known.**

- **C1.** The class methods that change an argument, a field, an enum, or a schema are held as the ones of `ActiveModel::Attributes` are (`FormWrites`): in a class body that the boot ran they are part of what was read, and anywhere else they take the types of the arguments they name.
- **C2.** Every schema that the booted app holds is asked A4 and A7. One that a text makes later is an unknown one, and then nothing has a type.
- **C3.** No schema uses `GraphQL::Execution::Next`, and no text names `execute_next` or `multiplex_next`. Its bodies are other ones, and this rule read the first ones.

**When nil goes.**

- **N1.** The type is non-null, and no text can turn the validation off. That is `validate` with anything but the literal `true`, `validate=`, `static_validator`, `validate_update`, `run_graphql_field`, and a call of `execute` or `multiplex` on a schema with options that the text does not spell.
- **N2.** No default casts to nil (A8).
- **N3.** An optional argument with `replace_null_with_default: true` loses its nil under the same two.
- **N4.** An optional argument that the query leaves out is not passed. The parameter then has its own default, which is nil or a literal of the declared class. Any other default leaves it untyped.

All of this can be asked of the booted app or of the texts, so the rule adds no premise.

## How much there is to type

Five published gems with a GraphQL API (decidim-api, -core, -meetings, and -proposals 0.32.3, and solidus_graphql_api 0.3.1) declare 125 arguments, counted from their text.

| Arguments | Count |
|---|---:|
| one of graphql-ruby's scalars | 88 |
| of these, required, with no `prepare` and no `loads` | 30 |
| a list | 6 |
| another type: an enum, an input object, JSON, or a type of the gem | 31 |

Where they arrive decides more than their types:

| The argument arrives as | Count |
|---|---:|
| a named keyword of `resolve` | 28 |
| a named keyword of a field's method | 21 |
| `**arguments`, or one hash | 7 |
| a reader of an input object, or a method of another class | 69 |

B3 costs `resolve` little: in these gems no text calls it but one line in solidus_graphql_api. It costs a field's method more, since `meeting`, `proposal`, and `components` are the names of other methods too, and only the checker can say whose a call is.
So the first part to build is `resolve` and the readers of input objects. The text cannot say how many keep their type. That count comes from a booted app, before any type is written by default.

## Open

- An argument with `loads:` gives a record of the app. It could have the model's type, through `object_from_id`, which is the app's own code. That is a rule of its own.
- A list could be typed as `Array[Integer?]`. The nil is real, and it would be a finding in every app that maps over a list, so it waits for a count on real apps.
- `def resolve(**args)` reads the keys of a hash. A hash has one type for all its values, so only named keywords have types.
- A subscription hands the same arguments to `subscribe` and `update` as to `resolve`.
