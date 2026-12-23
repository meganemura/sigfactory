# The arguments of a GraphQL method

graphql-ruby checks a query against the schema and hands each argument to a method of the app as a keyword. A rule on paper gives that keyword the class its argument declares. `ways.rb` runs 46 small schemas on graphql 2.6.17. In 33 the method, or the reader of an input object, gets another class or a nil that the declaration rules out. Eight hold, and five are writes that a frozen hash or a missing `super` refuses.

The rule already names `prepare`, `loads`, `load_` methods, field extensions, `rescue_from`, `type_error`, and `validate: false`. These are the ones beside them, by what decides each.

1. **The declaration is every definition of the name.** An argument may be defined twice, with a `visible?` that picks one for each query. Ask `all_argument_definitions` and take the union. An enum has the same question: its values may come from an `enum_values` of the app's own, which gives no type, and `value "NONE", value: nil` makes nil a value of an argument that must be given.
2. **The keyword is the argument's alone.** `extras: [:path]` on a field with an argument called `path` passes the path of the query, an `Array`. Extras of an extension join them.
3. **A default goes through the cast, so ask the cast.** `default_value: "3"` for an `Integer` gives nil, and so does `3.5`, with nothing that says so at boot. It is not a matter of dates. The default of an input object reaches the arguments inside, where a required one can then be nil. The booted app can cast each default, and what comes out joins the type, for the arguments inside an input object too.
4. **Nil stays out only where the validation runs.** `query.validate = false`, `static_validator:`, a hash of options handed to `execute`, and `run_graphql_field` of the library's own test helper each reach the method with nil for `"3"`. `use GraphQL::Subscriptions, validate_update: false` turns it off for updates. So the condition is on the names `validate`, `validate=`, `static_validator`, and `validate_update`, on options that the text does not spell, and on that helper.
5. **A call can enter in the middle.** `field.resolve(object, { v: "own" }, context)`, `mutation.resolve_with_support(v: "own")`, and `mutation.call_resolve(v: "own")` hand over what the caller gives. The checker sees no call of the method there. Each counts as a call of the method with values it cannot type, in a test as well.
6. **A reader of an input object is the library's.** A `def v` of the app's own replaces it, a `[]` of the app's own answers for all of them, and `overwrite_argument` in a method of the class writes the value. The type stands where the reader, `[]`, and `initialize` are the library's, and no text names `overwrite_argument` or `@ruby_style_hash`.
7. **Every schema that holds the type.** A second schema over the same query type has its own `rescue_from` and `type_error`. Ask each schema that the booted app holds, and count one made later as an unknown one.
8. **One way to run a query.** `use GraphQL::Execution::Next` brings another set of bodies. There a default takes no cast (`"2020-01-01"` stays a text for a date) both inside an input object and with `replace_null_with_default`, a value that `unauthorized_object` gives becomes the argument, and the hash of an input object can be written. The bodies of the rule are the first way's, so a schema with the second one, or a text that names `execute_next` or `multiplex_next`, gives no type.
9. **A Relay mutation keeps its arguments in one input object.** The field has one argument, `input`, and the library spreads it over the keywords of `resolve`. So the questions move with it: extras are compared with the arguments of the mutation and not of the field (`extras [:path]` beside an argument `path` gives an `Array`), and the bodies in between also hold `flatten_arguments` of the mutation and `to_kwargs` of its input class. A `to_h` of the input class is not read there.
10. **A bare `super` passes what the keywords hold now.** `def resolve(v:) = (v = v.to_s) && super` hands the method above a text, in a call that shows no argument. A call that shows no keyword and no splat gives a keyword nothing, but a bare `super` and a `(...)` are not such calls. Each counts as a call with every keyword of its def, at the type it has there.
11. **An input object has more than one way in.** `coerce_input` and `coerce_isolated_input` of the class build one with the cast and with no validation, so a required `Integer` reads nil for `"3"`. They count as `new` does.
12. **Ask the booted schema whether the validation is the library's.** A gem can change it as well as the app, and a trace module does it with one method: a `validate` that answers for itself gives nil for `"3"`. `validate_max_errors 0` does too, since the walk stops before it keeps an error. So ask each schema that its `static_validator` is the library's with every rule, that its trace answers `validate` with the library's own methods, and that `validate_max_errors` is nil or above 0. In the texts, `GraphQL::Query.new` with options that the text does not spell counts as `execute` does.

What holds: a validation that runs out of time refuses the query, and a parsed document handed on is still checked. The hash of a field's arguments is frozen, so a complexity, an analyzer, and a validator cannot write it. The library has three field extensions, for connections, for scopes, and for subscriptions, and each passes the arguments on. A subscription hands the same arguments to `subscribe` and `update`, so those two could have the types that its `resolve` has.

```bash
gem install graphql -v 2.6.17 --install-dir <folder>
GEM_PATH=<folder>:$(ruby -e 'puts Gem.default_dir') ruby verification/graphql_arguments/ways.rb [NAMES]
```

## The built rule

`built_ways.rb` puts 27 more apps through the conformance of the checkout that holds the rule (4c96c9f4b, graphql 2.6.17). In 22 a value outside the type arrives. By what decides each:

1. **A handler for a class that is not the app's.** The rule asks for handlers of `GraphQL::Error` and of the app's subclasses. `rescue_from(GraphQL::ExecutionError)` and `rescue_from(GraphQL::Schema::Validator::ValidationFailedError)` are missed, and so are `ArgumentError` (a `format` validator on broken bytes) and `NoMethodError` (a `length` validator on a number). What a handler gives becomes the argument. So a schema with a handler for any class that graphql-ruby or Ruby can raise gives no type, and a class that only the app raises is fine.
2. **A definition behind a flag.** An app hides an argument with `visible?` on the argument class, on its type, on an enum value, or on the schema. A required argument that is hidden is left out: a reader gives nil, and the keyword takes the default of the def, or is missing. A definition of a class above, which the hidden one covers by its name, answers in its place. A default whose enum value is hidden casts to nil. So where the app answers `visible?` on any of the four, required is not sure, and the declarations are those of every ancestor and not of the nearest.
3. **The default of the def.** The rule leaves it out for a required argument. A call of `resolve` with nothing, from a test or by `super()` from a def below, hands it over. It joins the type wherever a call that shows no such keyword may exist.
4. **Another way into `resolve`.** `public_send(__method__, v: "own")` spells no name. A module of a gem that holds a `resolve` and is mixed in ahead of the app's is not in the texts: ask the booted class which ancestors ahead of the def answer `resolve`.
5. **The validation turned off by a write with no call.** `query.validate &&= false` and `query.validate, _ = false, 1` hold no call node. Options from `JSON.parse(text, symbolize_names: true)` handed to `multiplex` hold any key, and so do the options of a class below `GraphQL::Query` with another name. So any options that the text does not spell count, for each class at or below `GraphQL::Query`. `use GraphQL::Subscriptions, validate_update: false` is not seen either, since the label is taken before its name is read.
6. **A `load_` method made by `define_method`** or by `class_eval`. Ask the booted class.
7. **A scalar of the library with a method of its own**, such as `def (GraphQL::Types::Int).validate_non_null_input(*, **) = nil`. The rule asks for `coerce_input` alone.

Two enum values of different classes write `def mixed: () -> ::String | ::Symbol`, which RBS refuses to parse, and the checker then stops on every file of the app. The union needs parentheses.

`typical_code.rb` asks the other side: does the type make a false finding? It puts 103 ordinary mutations in the shop, runs a query for each, and compares `sigfactory check` with the types off and on. No query fails, and 24 lines come with the types. Two of them say what a query can do (null for an optional argument). The others:

- **`ID` is a `String` and a foreign key is an integer** (8 lines): `Order.where(coupon_id: id)`, `find_by`, `new`, `update!`, `destroy_by`. Active Record casts the text. An `ID` that stays untyped loses little.
- **An enum is written as the class of its values** (8 lines): `where(status: status)`, `order(by => :desc)`, `pluck(by)`. Written as its values, `"paid" | "pending" | "shipped"`, it is as exact, and in a patched copy, with `ID` untyped too, the diagnostics of the app went from 36 to 20.
- **The model's own overloads** (6 lines): a `String` for an enum column, and a `Time` beside a `TimeWithZone`. Both are refused with no GraphQL in the app (`verification/query_arguments/hashes.rb`).

### After the fix

On b04146c6a the seven causes, the parentheses, and the two makers of false findings are closed. Where a flag or a def's default lets another value in, the rule widens the type and keeps it, so `built_ways.rb` asks only that every value is in the type. 17 newer apps ask what runs beside `visible?`: an enum value's `authorized?` that raises, a handler that raises the error of another one, an input object with a `prepare`, one whose only argument is hidden, `GraphQL::Schema::Visibility`, and five more ways to call `resolve` with nothing. 13 hold.

The other four are one cause: **a `visible?` that a text gives after the boot**, by `define_singleton_method` on an argument or on the schema, by `class_eval` of the argument class, or by a `prepend` in a method. The booted app showed none, so a required argument that is then hidden brings nil. A `visible?` that a text defines and the boot did not run should count as one that every declaration has.

`typical_code.rb` prints 9 lines more and not 24: two true ones, six of the model's own overloads, and `Order.order(by || :id)`, where the checker makes `:id` a `::Symbol`. That one goes with the same change as the others of its kind: a refusal of a query should stand only where no value of the type fits.

```bash
GEM_PATH=<folder>:$(ruby -e 'puts Gem.default_dir') ruby verification/graphql_arguments/built_ways.rb <checkout> [PART OF A NAME...]
SIGFACTORY=<checkout> SHOP=<booted shop with graphql> ruby verification/graphql_arguments/typical_code.rb <new folder>
```
