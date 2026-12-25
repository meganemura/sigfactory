# Values that a multiple assignment, a pattern, or a write inside an expression gives

Cases for `bin/probe`, with what they showed.

| File | What it asks | At 1c4ae4306 | At 67a3c61ab |
|---|---|---|---|
| `list_writes_cases.rb` | a list written in 30 ways, then changed on another line | 23 of 120 wrong | none |
| `first_alone_cases.rb` | `xs, = [1], 2`, handed to a method that changes it | wrong | none |
| `ruby_values_cases.rb` | what Ruby's own calls give, through a local, a variable, a target | 1 wrong at 2a6471d54 | none |
| `patterns_cases.rb` | variables and returns in `case` with `in`, and short names of modules | 7 of 20 wrong | none |
| `near_cases.rb` | forms near those: folds that make a writer, modules mixed in, returns in branches | not run | 1 of 35 wrong |
| `sent_writers_cases.rb` | `send` of a definer whose name is a value | 4 of 17 wrong | 4 of 17 wrong, none at 768b50d45 |
| `part_of_a_call_cases.rb` | a list that goes into a call and comes out as a part of its value | not run | at 768b50d45 none of 70 |
| `sent_anything_cases.rb` | the same send where neither class nor name is in the text | not run | at 768b50d45 5 of 11 wrong |
| `handed_out_cases.rb` | a list written inside an expression that gives it out, `@x \|\| (@x = [1])`, then changed by another method | not run | at b42c11e76 39 of 77 wrong |
| `given_back_cases.rb` | a list handed to a method that gives it back in 50 ways, then changed by the caller | not run | at b42c11e76 23 of 100 wrong |

A line that says `no variable Q@x in the signatures` means that the variable is untyped and left out.

At 72664fcac, where main has the first fixes, `list_writes`, `first_alone`, `patterns`, `ruby_values`, and `part_of_a_call` are all right, `sent_writers` and `near` as at 67a3c61ab.
