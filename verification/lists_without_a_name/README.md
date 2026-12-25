# A changed list or hash that no variable holds

`[1].push(x).last` changes a list where it is made, and the changed value leaves the def with no name on the way.
A guard that follows names from a changed collection to the result sees nothing there, so the def must be held by the change itself.

`cases.rb` has 198 forms: ten ways to get a list with no name, sixteen changes, seven changes of a hash, and five ways out of the def, with three controls that start with "right".
The value a form puts in is nil or a String, beside a list of Integers.

Run it from a checkout of the head under test, a third at a time (`PART=0`, `1`, `2`):

    PART=0 bundle exec bin/probe --checker scarp <this folder>/cases.rb

| Head | Wrong | Right | Untyped |
|---|---|---|---|
| b42c11e76 | 43 | 7 | 148 |
| main 72664fcac | 6 | 7 | 185 |
| 67e7f23eb | 6 | 7 | 185 |

The guard came to follow names alone in c694108f5. `test/probes/taken-elements`, `nil-arguments`, `rest-keys`, and `parts` hold rows of the same cause.

The six rows that stay wrong have a branch as the receiver: `(rand > 2 ? [2] : [1]).push(got)`.

`reaches_cases.rb` follows such a list through blocks, patterns, arguments, and writes: 71 forms, none wrong on main 72664fcac or on 67e7f23eb, two of the three controls typed.
`spelled_constant_cases.rb` gives a constant a class of the app in code that a string holds: 27 forms, at 67e7f23eb one is wrong, `eval("def Object.const_missing(_) = Box")`.
