# Values made of conditions

What `a && b` and `a || b` give where a part is a safe call or a condition of its own. Plain projects, run with bin/probe; a row that ends in `f` calls the method with false, `t` with true.

## A safe call before an `and` loses the nil

`safe_call_cases.rb`. `maybe(flag)&.upcase && "a"` is typed `::String`, and Ruby gives nil where `maybe` is nil. Wrong at main 115f99a47 with Steep 2.2.0 and with scarp 0.4.6, in 10 of 19 forms: directly, on a local, on an instance variable, with `and`, in parentheses, in a chain, with three parts, and with a predicate.

Right: a safe call stored in a local first, as the test of an `if` or a ternary, and before an `or`.

The cause is in Steep's reading of a safe call as a condition (`LogicTypeInterpreter`, `when :csend`). It says that the outcome "false" can happen, since the receiver may be nil, but gives it the type that the call itself has when false, which is no type at all for a String. The nil of the receiver is missing, and the `and` joins its right side with nothing.

## An `or` around an `and` around an `or`

`nested_cases.rb`. `(num && (word || :k)) || 1` is typed `::Integer | bool`, and Ruby gives the word. Wrong at main with both checkers. Steep types the parentheses with an object that holds what each outcome says of the locals, that object counts as a bool, and so the whole `and` becomes one. A change that reads the value out of the object (42c3be2af) closes it with Steep; scarp 0.4.6 still has it.

`../locals_again/nested_conditions.rb` puts such values together by chance, three deep (`TABLES=nested_conditions.rb` for `mixed.rb`). 400 of them with Steep at a70a14139: one wrong, by the safe call.

## Held as untyped

At 96d36629a the value of an `and` after a safe call, of a condition that holds two more, and a local written from a safe call in a condition and read where it is false, are untyped. `value_cases.rb` has 69 ways around the reading of the text, each called with false and with true: 0 wrong with scarp and with Steep, where main 115f99a47 has 12 wrong rows with scarp. 700 random conditions with scarp and 500 with Steep: 0 wrong.
