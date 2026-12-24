# Names that a library sends from its own settings

`names_run.rb` lets Ruby run each form, which ends with a send of the computed name `load`, and says whether `LibraryCalls` of CHECKOUT sees that call (`found`) or not (`MISSED`):

```
CHECKOUT=<a checkout of sigfactory> bundle exec ruby names_run.rb
```

At 0ac92c5d5 ten of 22 forms are missed that d89c79e1c finds:

1. **The path of a constant.** `Pager::DEFAULT` in a module whose own `Pager` inherits the constant is taken for the `Pager::DEFAULT` at the top, read and filled, and `module Foo; class Kit::Pager; DEFAULT = { search: pick }` for a constant of `Foo::Kit::Pager`.
2. **A read with a block that gets the hash.** `DEFAULT.each_with_object(DEFAULT) { |(key, _), all| all[key] = pick }`.
3. **A method that answers under a name that no text spells whole.** `define_singleton_method("#{n}_method")`, `method_missing`, and the methods of Ruby's own objects (`to_sym`, `original_name`).
4. **The app's own text**, which is not among the texts that are read: a computed name put in the library's hash, and a class of the app, or an OpenStruct, with a method of the name.

Missed at both: a method that gives the hash (`def self.options = DEFAULT`), a second constant that holds it, `const_get` and `const_set` by a name from a loop, and `fetch` with a default whose key no text writes.
