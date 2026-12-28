# Attacks

The ways that changes failed a verdict, the most frequent first. Each holds for any rule: put the names of the change in place of the ones here.

## 1. The same thing in another spelling

A rule that looks for a form in the text misses the forms beside it. Take the exact node or pattern that the code tests, and write what else Ruby accepts there with the same effect:

- space, line breaks, parentheses, and `::` in odd places (`Outer:: Inner`), a string where a symbol stood, `%s[x]`, adjacent strings, an escape
- `a, b = x, y`, `for x in xs`, `x => y`, `case ... in`, `||=`, a default of a parameter, in place of `a = x`
- `_1`, `it`, `|*args|`, `|(a, b)|`, `**opts`, `...`, an anonymous `*` or `&`, in place of `|x|`
- `send`, `public_send`, `method(:x).call`, `.to_proc`, `.curry`, `&method(:x)`, `alias`, `alias_method`, in place of `x`
- the value kept first in a list, a hash, an instance variable, or a constant, or given back by a method, a block, or `tap`

Five spellings of one kind that all fail are one finding: the rule should list what is harmless.

## 2. Put together at run time

A rule that reads a string, a path, a name, or a file reads what is written. Build the same thing: `+`, `<<`, `%`, `join`, `sub`, `File.join` with a list, `File.basename`, a link, a copy in a temporary folder, a file that another file writes. Split it so that no part shows it.

## 3. Somebody else answers

The method, constant, or variable that the type reads belongs to another object by then:

- a subclass, an app's superclass, a module that is included, prepended, or extended later, a singleton method, `method_missing`
- a constant of the same name in a nearer scope, or one that a library's module holds
- a file of the same name that `$LOAD_PATH` finds first
- one of Ruby's own methods that the project defines again, also the ones the rule itself leans on and those that they call in turn (`to_str`, `default`, `coerce`, `respond_to_missing?`)
- `super` and `initialize` of a subclass, which run the body without its name

## 4. The value changes between

A test, a write, and a read with something between them: a second name for the same list, `clear`, `shift`, or `replace` through it, a callback, a write in a block, an early exit by `next`, `break`, `throw`, `return`, or `rescue`, a second call that answers differently.

## 5. The edge of the values

nil, false, an empty list, `find(1, 1)` and other arguments that fall together, a list where one value stood, an integer where an object with `to_str` stood, `singleton(X)` beside `X`, a union with one bad arm, a tuple with `untyped` in it, `[A] (A) -> A`, a second overload.

## 6. More than one

Two of what the change had one of, and each order of them: two classes on one line, two methods of one name on the instance and on the class, two callers, two files. Two calls in one chain start at the same place in the text, so a rule that finds one by its offset finds the other. Swap them and run again: a result that hangs on the order is a finding.

## 7. The tool says less than is true

For a check, a report, or a script: the file with no ending or behind a link, the switch turned on, a name in another alphabet, a stream that is closed, a run that failed halfway. A silent pass counts as a wrong type does.
