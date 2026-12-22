# What `@x ||= value` gives

`@x ||= value` gives the old value of `@x` where it is truthy, else `value`.
Steep and scarp type the expression from `value` alone, wherever it stands.

- `cases.rb` attacks the rule that gives a method ending with `@x ||= value`
  the type decided for `@x`, without nil and false, joined with the value's.
  Run it with `bundle exec bin/probe --env SIGFACTORY_IVAR_MEMO=1`, and with
  `SIGFACTORY_IVAR_MEMO=0` for the same rows without the rule.
- `inner_cases.rb` holds the same expression where something reads it in place:
  `(@y ||= "all").downcase`, an argument, a local, another variable. It needs
  no switch.

## Result

On main 3c9676ba and on 06b9242c with the memo rule, with Steep and scarp alike:

- At the end of a body, each row that asks about the old value is typed right or
  left untyped. The rows that fail are lists and hashes whose type is wrong before the
  memo reads them: the last seven rows of `inner_cases.rb` fail without a memo.
- Read in place, the type is the value's alone in 10 rows: an instance variable
  that also holds a Symbol gives `::String` for `(@y ||= "all").downcase`, on a
  class's own variable and on a global too.

## Condition

One rule covers both places. `x ||= value` has the type decided for `x` without
nil and false, joined with the value's type, wherever the expression is read.
Where the checker cannot be told that type, what is read from the expression is
untyped, unless the type decided for `x` without nil and false is the value's
own. A global has no decided type, so an expression on one is untyped.
