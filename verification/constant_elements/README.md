# The element types of a list or a hash that a constant holds

`lists_cases.rb` are cases for `bin/probe`. Each declares the constant with its element types, as a rule that reads the literal would write it, and changes the list with no plain name of the constant beside the change. The type of `NAMES.last` must be untyped, or hold the value.

Conditions a rule needs, each with cases that give a wrong type where it is missing:

- The constant is reached by a text that spells more than its last name (`const_get("Q::NAMES")`), or by a computed one (`const_get(name)`, `constants.each`).
- A method that ends with the constant is run with no text that names it: `to_ary`, `to_a`, and `to_hash` by `Array()`, `Hash()`, and `Array.try_convert`; `method_missing` and `const_missing` by any name; `names` and `[]` by `(q.names ||= []) << 1` and `(q[0] ||= []) << 1`, whose nodes are no plain calls.
- The app gives a reading method another body, by `class Array; def first(*) = push(1); end` or a module that `Array` prepends.

## The rule in lib/sigfactory/constant_elements.rb

`changed_run.rb` asks `LiteralConstants` of CHECKOUT about each way of `changed_forms.rb` to change a list whose name stands only where the rule allows, runs it, and prints HOLE where the list then holds a value that its element type does not:

```
CHECKOUT=<a checkout of sigfactory> bundle exec ruby changed_run.rb
```

At 4a99ac895 two of 45 are holes:

1. `OTHER = KINDS = ["a", "b"]`, then `OTHER << 1`. Both names hold one list, and only the uses of `KINDS` are read. A write of the name whose value something takes has to count as a use. The type is also wrong in a booted shop.
2. `const_get("Shop::KINDS").where` with a `where` that the app gives Array. The calls that say "the value was a class" are not asked whether the texts define them.

170 reads and walks of lists and tables in a booted shop, each on a constant of its own, gave types that hold what Ruby gives. One of them brings a line for code that runs: with element types, `RATES.inject { |a, b| a * 0.5 + b }` on Integers is refused, since RBS lets a fold with no start value give an element alone.
