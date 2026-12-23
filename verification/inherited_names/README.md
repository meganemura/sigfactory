# A mixin whose name two places hold

A refusal is left out where the class answers every name, because its superclass or a mixin has a `method_missing`. Which module a name means is a question for Ruby: the nesting, then the ancestors of the innermost class, then the top level. `forms.rb` writes 38 small classes where one of two modules of a name has the `method_missing`, asks Ruby whether `Row.new.total` and `Row.total` run, and compares that with what `sigfactory check` reports.

```bash
SIGFACTORY=<checkout> ruby verification/inherited_names/forms.rb FOLDER
```

76 calls with scarp:

| | right | an error that is hidden | a call that works and is reported |
| --- | --- | --- | --- |
| the top level alone | 52 | 23 | 1 |
| the ancestors as well | 60 | 11 | 5 |

The four new reports have two places that hold the name, where the text does not say which was there when the line ran: the superclass is reopened below, its constant is removed, `Say ||= Quiet` finds the outer one, `include Say, Front` looks both up before it includes either.

Hidden still, and in plain sight: a module that is prepended and holds the name (`prepend Front`, on the class or on its superclass), `Up::Say = Quiet`, `Say, Two = Quiet, 2`, and a module written inside `class << self`. The others name nothing the text settles, or `undef_method`, or a `method_missing` that takes some names alone.
