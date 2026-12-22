# The arguments of a GraphQL method

graphql-ruby checks a query against the schema and hands each argument to a method of the app as a keyword. A rule on paper gives that keyword the class its argument declares. `ways.rb` runs 32 small schemas on graphql 2.6.17. In 24 the method, or the reader of an input object, gets another class or a nil that the declaration rules out. Three are controls that hold, and five are writes that a frozen hash or a missing `super` refuses.

The rule already names `prepare`, `loads`, `load_` methods, field extensions, `rescue_from`, `type_error`, and `validate: false`. These are the ones beside them, by what decides each.

1. **The declaration is every definition of the name.** An argument may be defined twice, with a `visible?` that picks one for each query. Ask `all_argument_definitions` and take the union. An enum has the same question: its values may come from an `enum_values` of the app's own, which gives no type, and `value "NONE", value: nil` makes nil a value of an argument that must be given.
2. **The keyword is the argument's alone.** `extras: [:path]` on a field with an argument called `path` passes the path of the query, an `Array`. Extras of an extension join them.
3. **A default goes through the cast, so ask the cast.** `default_value: "3"` for an `Integer` gives nil, and so does `3.5`, with nothing that says so at boot. It is not a matter of dates. The default of an input object reaches the arguments inside, where a required one can then be nil. The booted app can cast each default, and what comes out joins the type, for the arguments inside an input object too.
4. **Nil stays out only where the validation runs.** `query.validate = false`, `static_validator:`, a hash of options handed to `execute`, and `run_graphql_field` of the library's own test helper each reach the method with nil for `"3"`. `use GraphQL::Subscriptions, validate_update: false` turns it off for updates. So the condition is on the names `validate`, `validate=`, `static_validator`, and `validate_update`, on options that the text does not spell, and on that helper.
5. **A call can enter in the middle.** `field.resolve(object, { v: "own" }, context)`, `mutation.resolve_with_support(v: "own")`, and `mutation.call_resolve(v: "own")` hand over what the caller gives. The checker sees no call of the method there. Each counts as a call of the method with values it cannot type, in a test as well.
6. **A reader of an input object is the library's.** A `def v` of the app's own replaces it, a `[]` of the app's own answers for all of them, and `overwrite_argument` in a method of the class writes the value. The type stands where the reader, `[]`, and `initialize` are the library's, and no text names `overwrite_argument` or `@ruby_style_hash`.
7. **Every schema that holds the type.** A second schema over the same query type has its own `rescue_from` and `type_error`. Ask each schema that the booted app holds, and count one made later as an unknown one.
8. **One way to run a query.** `use GraphQL::Execution::Next` brings another set of bodies. There a default takes no cast (`"2020-01-01"` stays a text for a date) both inside an input object and with `replace_null_with_default`, a value that `unauthorized_object` gives becomes the argument, and the hash of an input object can be written. The bodies of the rule are the first way's, so a schema with the second one, or a text that names `execute_next` or `multiplex_next`, gives no type.

What holds: the hash of a field's arguments is frozen, so a complexity, an analyzer, and a validator cannot write it. The library has three field extensions, for connections, for scopes, and for subscriptions, and each passes the arguments on. A subscription hands the same arguments to `subscribe` and `update`, so those two could have the types that its `resolve` has.

```bash
gem install graphql -v 2.6.17 --install-dir <folder>
GEM_PATH=<folder>:$(ruby -e 'puts Gem.default_dir') ruby verification/graphql_arguments/ways.rb [NAMES]
```
