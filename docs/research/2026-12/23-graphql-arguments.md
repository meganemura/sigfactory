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
This page is the rule, from runs of graphql 2.6.17 on Ruby 3.4.10. A review ran 46 more schemas against its first two texts and 27 against the build, and the rule below is what came of them.
The `resolve` of a mutation or a resolver and the readers of input objects are built: `Sigfactory.graphql_type_arguments = true` turns them on, and they are off by default. The method of a field is still on paper.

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

- A required argument was never nil in a query that passed the whole validation, and one with `required: false` is nil when the query says `null`. A default does not change that, and `replace_null_with_default: true` does.
- A default goes through the same cast, which reads what it does not know as nil: `"3"` for an `Integer`, a `Time` for an `ISO8601DateTime`. Nothing says so at boot.
- The nil in a list comes from a variable that can be null inside a list, `[$x]`. The library accepts it with a warning.

The library also accepts, with a warning, a variable of another type in a fragment that two operations share:

```graphql
mutation B($v: String) { ...F }
mutation A($v: Int!) { change(count: $v) { ok } }
fragment F on Mutation { change(count: $v) { ok } }
```

Run as `B` with `v: "x"`, it hands nil to `count: Integer`. Only a schema that sets `allow_legacy_invalid_variable_usages(false)` refuses it. The setting is nil by default, so by default any request can bring a nil to a required argument.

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
| a `static_validator` with fewer rules, `validate_max_errors 0`, or a trace module with its own `validate` | nil where the argument is required |
| a schema that does not set `allow_legacy_invalid_variable_usages(false)` | nil where the argument is required |
| a Relay mutation with its own `flatten_arguments`, or an input class with its own `to_kwargs` | what the app returns |
| a bare `super` after `count = count.to_s` | what the keyword holds there |
| `coerce_input` or `coerce_isolated_input` of an input object | an object that no validation saw |
| `visible?` on the argument, its type, a value of its enum, or the schema | nothing for a required argument, the value of a definition that the hidden one covers, or nil for a default whose value is hidden |
| `rescue_from(ArgumentError)`, or a handler for a class of graphql-ruby | what the handler gives |
| a call of `resolve` with nothing, or `super()` | the default of the def, also where the argument is required |
| a module of a gem with its own `resolve`, mixed in ahead | what the module passes on |
| `query.validate &&= false`, or `multiplex(JSON.parse(text, symbolize_names: true))` | nil where the argument is required |
| `use GraphQL::Execution::Next` | a default with no cast, and more: other bodies run |

These changed nothing: `ready?` and `authorized?` that write into their own `**args`, a trace that writes into the arguments, `load_count` in an object type for an argument with no `loads:`, a scalar of the app's own that is also called `Int`, and a write into a hash that an input object gives.

## The rule

The booted app holds the schemas with their types, so a declaration is read there and never from the text.
Where a condition asks for a name in the texts, any spelling counts: a call, a symbol, or a string.

**The value is what the cast gave.**

- **A1.** The type under the non-null wrapper is one of graphql-ruby's own scalars in the table but `BigInt` and `JSON`, an enum, or an input object. An enum gives the union of its values, nil among them, up to 50, and none where the app defines its `enum_values`. A list has no type, and neither has an `ID` (below). A scalar with any method of the app's own gives none.
- **A2.** Every definition of the argument that a query may meet counts, and their types join. On a class and what it inherits, that is the nearest one, and the ones above it as long as the nearer ones may be hidden. One may be hidden where the app answers `visible?` for the argument, for its type, for every value of its enum, or for the schema. Then the query may leave the argument out, however it is declared, and a default whose enum has a value that may be hidden can be nil. A `visible?` that a text may give one of them after the boot takes every type away, since the booted app does not show it.
- **A3.** The argument has no `prepare` and no `loads`, and a resolver has no `load_` method for it. An input object has no `prepare` of its own.
- **A4.** Every body between the query and the method is graphql-ruby's own and one that was read: the cast of the type, the argument's, the field's, the resolver's, and the schema's `type_error`. An app's `BaseArgument` and `BaseField` that add nothing keep it so. Ruby's own methods that these bodies call, such as `new` and `public_send`, count too. A Relay mutation adds `flatten_arguments` and the `to_kwargs` of its input class.
- **A5.** The field has only graphql-ruby's own extensions, for connections, for scopes, and for subscriptions. Each passes the arguments on, and their hash is frozen.
- **A6.** No extra of the field or of an extension has the keyword of the argument. For a Relay mutation, these are the arguments of the mutation and not of the field, whose only argument is `input`.
- **A7.** Each class that a schema has a `rescue_from` for is defined by the app or by another gem, and not by Ruby, by a gem that Ruby ships, or by graphql-ruby, since their bodies run on the way and may raise it. Where the app answers `visible?` anywhere, no schema has a handler at all, since that body runs on the way too. A validator of the app's own on an argument or an input object, or an `authorized?` of the app's own on an enum's value, may raise any error, so it takes the type away.
- **A8.** Each default is cast in the booted app, and the class of what comes out joins the type. The default of an input object goes through the arguments inside it, and what they get joins theirs.

**The method is the one that runs, and nothing else hands it a value.**

- **B1.** For a field with no resolver, it is the method that an object of the type answers for the field's `resolver_method`. For a resolver, it is its `resolve_method`. The parameter is a keyword of the argument's `keyword`, which `as:` changes.
- **B2.** A method that several fields reach, as one of an interface or of a base mutation does, takes the union over all of them, and has no type where one of them gives none.
- **B3.** Every other call of the method counts as for a private method (`Parameters`): the checker reached it and typed what it passes, or the parameter has no type. So does a name that something may call, but for the declaration of the field itself. A call that shows it has no keyword and no splat gives the parameter nothing. A bare `super` and a `(...)` show nothing and pass every keyword of their def.
- **B4.** No text, a test among them, calls into the middle: `resolve_with_support`, `call_resolve`, and a `resolve` with arguments on a receiver that is not known to be no field and no resolver. Where `subscribe` and `update` get types, `resolve_subscribe` and `resolve_update` join these.
- **B5.** No text writes `@prepared_arguments`.
- **B6.** A reader of an input object has the type where the reader, `[]`, and `initialize` are graphql-ruby's own on the class, and no text makes one with `new`, `coerce_input`, or `coerce_isolated_input`, names `overwrite_argument`, or names `@ruby_style_hash`.
- **B7.** Each class or module that answers `resolve` ahead of the def has a text of the app that defines it, so the rules on `super` read what it passes. The booted app says which there are.

**Nothing changes the declaration after the boot, and every schema is known.**

- **C1.** The class methods that change an argument, a field, an enum, or a schema are held as the ones of `ActiveModel::Attributes` are (`FormWrites`): in a class body that the boot ran they are part of what was read, and anywhere else they take the types of the arguments they name.
- **C2.** Every schema that the booted app holds is asked A4 and A7. One that a text makes later is an unknown one, and then nothing has a type.
- **C3.** No schema uses `GraphQL::Execution::Next`, and no text names `execute_next` or `multiplex_next`. Its bodies are other ones, and this rule read the first ones.

**When nil goes.** A required argument that may be nil has no type: with the nil written, the check would refuse each use of an argument that the app declares as required.

- **N1.** The type is non-null, and no text can turn the validation off. That is `validate` with anything but the literal `true`, `validate=`, `static_validator`, `validate_update`, `run_graphql_field`, a write of `validate` in any other form, and a call of `execute` or `multiplex`, or a `new` that may make a `GraphQL::Query`, with options that the text does not spell. For `multiplex`, those are the keys of each hash in the list. Each booted schema is asked too: its `static_validator` is the library's with every rule, its trace answers `validate` with the library's method, `validate_max_errors` is nil or above 0, and `allow_legacy_invalid_variable_usages` is false.
- **N2.** No default casts to nil (A8).
- **N3.** An optional argument with `replace_null_with_default: true` loses its nil under the same two.
- **N4.** An optional argument that the query leaves out is not passed. The parameter then has its own default, whose type joins: nil, or a literal. Any other default leaves it untyped. A def with no default never runs without the argument. The same holds for a required one where some text calls `resolve`, or a `super` in one, and may leave a keyword out; there a default of nil leaves it untyped.

All of this can be asked of the booted app or of the texts, so the rule adds no premise.

## What the types refuse

A review wrote 103 ordinary mutations into a sample app, sent a query to each, and compared `sigfactory check` with the types off and on. No query failed, and the first build added 24 lines.

- An `ID` is a `String`, and right code hands it to an integer key: `Order.where(coupon_id: id)`. Active Record casts the text. So an `ID` stays untyped.
- An enum was written as the class of its values, so `where(status: status)` and `order(by => :desc)` were refused. Written as its values, both pass.

The build now adds 9 lines and takes one away. Two say what a query can do: null for an optional argument. Six are refused with no GraphQL in the app too, such as a `String` for an enum column. One is wrong: `Order.order(by || :id)`, where the checker takes the `:id` for a `Symbol` once `by` has a type.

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
So `resolve` and the readers of input objects came first. The text cannot say how many keep their type. That count comes from a booted app, before any type is written by default.

## What is built

- `lib/sigfactory/booted/graphql_arguments.rb` asks the booted app: A1 to A8, C2, C3, and the schema's part of N1.
- `lib/sigfactory/rails/graphql_uses.rb` reads the texts: B3 to B6, C1, and the rest of N1.
- The contract [graphql_arguments](../../../verification/contracts/gems/graphql/graphql_arguments/) holds the 58 bodies of graphql-ruby between the query and the method. Where the app's lock holds another body, nothing has a type.
  The bodies were read in 2.6.17 and 2.6.16, which differ in two of the 58. Eight more are unread in 2.6.15, 18 in 2.5.26, and 21 in 2.4.18. The setting for variables exists from 2.6.13, so an earlier version could give a type to optional arguments alone.
- `verification/graphql/arguments_conformance.rb` loads 76 small apps, each in a process of its own, sends each real queries, and compares what arrived with the type. In 20 apps the types must stay, and in 56 something lets another value in and at least one type must go. It passes on 2.6.14 to 2.6.17.

With the setting for variables left out, a schema keeps only the types of optional arguments, and `sigfactory untyped` names the setting for the others.

## Open

- An argument with `loads:` gives a record of the app. It could have the model's type, through `object_from_id`, which is the app's own code. That is a rule of its own.
- A list could be typed as `Array[Integer?]`. The nil is real, and it would be a finding in every app that maps over a list, so it waits for a count on real apps.
- `def resolve(**args)` reads the keys of a hash. A hash has one type for all its values, so only named keywords have types.
- A subscription hands the same arguments to `subscribe` and `update` as to `resolve`.
