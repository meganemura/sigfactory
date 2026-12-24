# Names that a library sends from its own settings

Unfinished. `names_run.rb` lets Ruby run each form, which ends with a send of the computed name `load`, and says whether `LibraryCalls` of CHECKOUT sees that call (`found`) or not (`MISSED`).

First run, at 0ac92c5d5 beside d89c79e1c. Missed by the new rule and found before it:

- a namesake of the path, read and filled: `Pager::DEFAULT` in a module whose own `Pager` inherits the constant, beside a `Pager::DEFAULT` at the top;
- a class of a path in a module: `module Foo; class Kit::Pager; DEFAULT = { search: pick }`;
- a block that fills the hash it is handed (`each_with_object(DEFAULT) { |(key, _), all| all[key] = pick }`).

The other missed forms are missed before the rule too. The forms of `answers` do not show a difference yet: they send what a parameter answers, which was never seen, and need a constant or a global at the start of the chain.

Next: those forms again with `Kit.handler.should_method`; a method of Ruby's own under the name (`to_sym`, `original_name`); an app's own text that fills the library's hash or defines the method by a computed name.
